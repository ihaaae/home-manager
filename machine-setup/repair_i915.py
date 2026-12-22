#!/usr/bin/python3 -I
"""Enable Intel graphics and the paired Keychron at the Pop!_OS unlock prompt."""

import argparse
import fcntl
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

BOOT = Path('/boot')
ESP = BOOT / 'efi'
ENTRY = ESP / 'loader/entries/Pop_OS-current.conf'
RESCUE = ENTRY.with_name('pop-before-i915.conf')
BACKUP = Path('/var/backups/pop-before-i915')
CONFIG = Path('/etc/dracut.conf.d/90-early-i915.conf')
SETTING = b'add_drivers+=" i915 "\n'
BLUEZ = Path('/var/lib/bluetooth')
INPUT = Path('/sys/class/input')
ADDRESS = r'(?:[0-9A-F]{2}:){5}[0-9A-F]{2}'


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def publish(source, target):
    # Keep the old file usable until the complete replacement is on the same filesystem.
    with tempfile.TemporaryDirectory(dir=target.parent) as directory:
        staged = Path(directory) / 'new'
        shutil.copyfile(source, staged)
        expected = digest(source)
        require(digest(staged) == expected, f'Copy failed: {target}')
        os.sync()
        staged.replace(target)
        os.sync()
        require(digest(target) == expected, f'Verification failed: {target}')


def keyboard():
    devices = set()
    for event in INPUT.glob('event*'):
        device = event / 'device'
        if (device / 'name').read_text().strip() != 'Keychron K3 Max Keyboard':
            continue
        ids = [(device / 'id' / field).read_text().strip() for field in ('bustype', 'vendor', 'product')]
        if ids == ['0005', '3434', '0a38']:
            devices.add(tuple((device / field).read_text().strip().upper() for field in ('phys', 'uniq')))
    require(len(devices) == 1, 'Connect one Keychron K3 Max via Bluetooth before check or apply')
    adapter, peer = devices.pop()
    require(re.fullmatch(ADDRESS, adapter) and re.fullmatch(ADDRESS, peer), 'Invalid Bluetooth address')
    info = BLUEZ / adapter / peer / 'info'
    require(info.is_file(), 'Keychron pairing not found; pair the keyboard first')
    data = info.read_bytes().splitlines()
    require(b'Trusted=true' in data and any(line in data for line in (b'[LongTermKey]', b'[LinkKey]')),
            'Pair and trust the Keychron before building the boot image')
    return adapter, peer


def settings(adapter, peer):
    # The stock bluetooth module copies all BlueZ state. Filter it on every rebuild,
    # including kernel updates after another device has been paired.
    return SETTING + f'''add_dracutmodules+=" bluetooth "
add_drivers+=" btusb btintel hid_generic "
force_drivers+=" uhid "
for _bt in /var/lib/bluetooth/* /var/lib/bluetooth/{adapter}/* /var/lib/bluetooth/{adapter}/cache/*; do
    [[ -e $_bt ]] || continue
    case $_bt in
        /var/lib/bluetooth/{adapter}|/var/lib/bluetooth/{adapter}/{peer}|/var/lib/bluetooth/{adapter}/cache/{peer}) continue ;;
        /var/lib/bluetooth/{adapter}/settings|/var/lib/bluetooth/{adapter}/identity|/var/lib/bluetooth/{adapter}/cache) continue ;;
    esac
    [[ ${{_bt##*/}} =~ ^[a-zA-Z0-9:._-]+$ ]] || exit 1
    remove_items+=" $_bt "
done
unset _bt
'''.encode()


def inspect(image, version, *, pairing=None):
    listing = subprocess.check_output(['lsinitrd', image], text=True)
    modules = ['crypt', 'lvm', 'plymouth']
    items = ['systemd-cryptsetup', 'crypttab', 'lvm', 'plymouthd']
    drivers = ['dm-crypt', 'nvidia', 'nvidia-drm', 'nvidia-modeset', 'nvidia-uvm']
    if pairing:
        modules += ['bluetooth', 'dbus']
        drivers += ['i915', 'bluetooth', 'btusb', 'btintel', 'uhid', 'hid-generic']
        items += ['bluetoothd', 'bluetooth.target.wants/bluetooth.service',
                  'intel/ibt-1040-0041.sfi', 'intel/ibt-1040-0041.ddc']
        adapter, peer = pairing
        records = set(re.findall(r'\bvar/lib/bluetooth/(\S+)', listing))
        require(f'{adapter}/{peer}/info' in records, 'Missing Keychron pairing in image')
        allowed = {adapter, f'{adapter}/settings', f'{adapter}/identity', f'{adapter}/cache',
                   f'{adapter}/cache/{peer}', f'{adapter}/{peer}'}
        require(all(path.rstrip('/') in allowed or path.startswith(f'{adapter}/{peer}/')
                    for path in records), 'Unexpected Bluetooth data in image; refusing installation')
    for module in modules:
        require(module in listing.splitlines(), f'Missing dracut module: {module}')
    for item in items:
        require(re.search(rf'/{re.escape(item)}(?: -> .*)?$', listing, re.MULTILINE), f'Missing: {item}')
    for driver in drivers:
        pattern = rf'/modules/{re.escape(version)}/.*/{driver}\.ko(?:\.(?:xz|gz|zst))?$'
        require(re.search(pattern, listing, re.MULTILINE), f'Missing kernel driver: {driver}')


def repair(action, version):
    local = BOOT / f'initrd.img-{version}'
    entry = ENTRY.read_text()
    paths = re.findall(r'^initrd\s+(/EFI/Pop_OS-[\da-fA-F-]{36})/initrd\.img$', entry, re.MULTILINE)
    require(len(paths) == 1 and len(re.findall(r'^initrd\s', entry, re.MULTILINE)) == 1,
            'Unexpected current initrd entry')
    prefix = paths[0]
    folder = ESP / prefix.lstrip('/')
    kernel = folder / 'vmlinuz.efi'
    efi = folder / 'initrd.img'
    require(re.findall(r'^linux\s+(\S+)', entry, re.MULTILINE) == [prefix + '/vmlinuz.efi']
            and len(re.findall(r'^title ', entry, re.MULTILINE)) == 1
            and 'rd.luks.uuid=' in entry, 'Unexpected kernel or LUKS options')
    require(not local.is_symlink() and (BOOT / 'initrd.img').resolve() == local
            and digest(kernel) == digest(BOOT / f'vmlinuz-{version}'),
            'Current boot entry does not match the running kernel. Check pending updates.')
    require(not CONFIG.is_symlink(), 'Unexpected dracut configuration symlink')

    saved = BACKUP / 'initrd.img'
    pairing_file = BACKUP / 'keyboard'

    def saved_pairing():
        if not pairing_file.exists():
            return None  # Backups from the original graphics-only repair.
        pair = pairing_file.read_text().split()
        require(len(pair) == 2 and all(re.fullmatch(ADDRESS, value) for value in pair),
                'Invalid keyboard backup metadata')
        return pair

    def check_config():
        pair = saved_pairing()
        require(CONFIG.read_bytes() == (settings(*pair) if pair else SETTING), 'Dracut configuration changed')

    fallback = entry.replace(prefix + '/vmlinuz.efi', prefix + '/before-i915.efi')
    fallback = fallback.replace(prefix + '/initrd.img', prefix + '/before-i915.img')
    fallback = re.sub(r'^title .*$', 'title Pop!_OS before i915 repair', fallback, flags=re.MULTILINE)
    copies = [(BACKUP / 'vmlinuz.efi', folder / 'before-i915.efi'),
              (saved, folder / 'before-i915.img'), (BACKUP / 'rescue.conf', RESCUE)]

    def verify_backup():
        require((BACKUP / 'current.conf').read_text() == entry
                and (BACKUP / 'rescue.conf').read_text() == fallback
                and digest(BACKUP / 'vmlinuz.efi') == digest(kernel)
                and digest(saved) == (BACKUP / 'original.sha256').read_text()
                and (BACKUP / 'version').read_text() == version,
                'Backup damaged or boot configuration changed; refusing to overwrite it')

    def verify_installation():
        verify_backup()
        installed = (BACKUP / 'installed.sha256').read_text()
        check_config()
        require(digest(local) == digest(efi) == installed, 'Installed files changed')
        for source, target in copies:
            require(digest(source) == digest(target), f'Recovery file changed: {target}')
        require(pairing_file.exists(), 'Graphics-only installation: roll back before adding Bluetooth')
        inspect(local, version, pairing=saved_pairing())
        print('Verified both installed images, dracut configuration and recovery files.')

    def rollback():
        verify_backup()
        original = digest(saved)
        installed = (BACKUP / 'installed.sha256').read_text()
        for image in (local, efi):
            require(digest(image) in (original, installed), f'Unrelated change: {image}')
        for source, target in copies:
            require(not target.exists() or digest(target) == digest(source),
                    f'Unrelated change: {target}')
        if CONFIG.exists():
            check_config()
        for image in (efi, local):
            if digest(image) != original:
                publish(saved, image)
        CONFIG.unlink(missing_ok=True)
        for _, target in reversed(copies):
            target.unlink(missing_ok=True)
        os.sync()
        archive = BACKUP.with_name('pop-before-i915-' + str(BACKUP.stat().st_mtime_ns))
        BACKUP.rename(archive)
        print(f'Original images restored. Backup retained at {archive}')

    if action == 'rollback':
        rollback()
        return

    if action == 'verify':
        verify_installation()
        return

    require(digest(local) == digest(efi), 'Local and EFI initramfs differ')
    require(not BACKUP.exists() and not CONFIG.exists() and not any(t.exists() for _, t in copies),
            'Existing configuration or backup; use verify or rollback, not apply')
    pairing = keyboard()
    print('The boot image will contain Bluetooth pairing keys. The EFI partition is not encrypted.', flush=True)
    inspect(local, version)
    original = digest(local)
    with tempfile.TemporaryDirectory(dir=BACKUP.parent) as directory:
        work = Path(directory)
        candidate = work / 'new.img'
        (work / CONFIG.name).write_bytes(settings(*pairing))
        subprocess.run(['dracut', '--no-uefi', '--add-confdir', work, candidate, version], check=True)
        inspect(candidate, version, pairing=pairing)
        needed = kernel.stat().st_size + 2 * max(local.stat().st_size, candidate.stat().st_size) + 16 * 1024**2
        require(shutil.disk_usage(ESP).free >= needed, 'Not enough space on the EFI partition')
        if action == 'check':
            print('Trial build verified. No boot files changed.')
            return

        backup = work / 'backup'
        backup.mkdir()
        shutil.copyfile(local, backup / 'initrd.img')
        shutil.copyfile(kernel, backup / 'vmlinuz.efi')
        (backup / 'current.conf').write_text(entry)
        (backup / 'rescue.conf').write_text(fallback)
        (backup / 'version').write_text(version)
        (backup / 'keyboard').write_text(' '.join(pairing))
        (backup / 'original.sha256').write_text(original)
        (backup / 'installed.sha256').write_text(digest(candidate))
        require(digest(efi) == digest(local) == original and ENTRY.read_text() == entry
                and not CONFIG.exists(), 'Boot files changed during build')
        backup.rename(BACKUP)
        os.sync()
        verify_backup()
        try:
            for source, target in copies:
                publish(source, target)
            publish(work / CONFIG.name, CONFIG)
            publish(candidate, local)
            publish(candidate, efi)
            verify_installation()
        except (Exception, KeyboardInterrupt):
            print('Installation failed; attempting rollback. Do not reboot until verified.', file=sys.stderr)
            rollback()
            raise
        print('Hold Space at boot for “Pop!_OS before i915 repair”. No reboot requested.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['check', 'apply', 'verify', 'rollback'])
    args = parser.parse_args()
    require(os.geteuid() == 0 and os.uname().nodename.split('.')[0] == 'pop-os',
            'Run with sudo on pop-os only')
    os.umask(0o077)
    os.environ['PATH'] = '/usr/sbin:/usr/bin:/sbin:/bin'
    require(subprocess.check_output(['findmnt', '-no', 'FSTYPE', '--mountpoint', ESP],
                                    text=True).strip() == 'vfat', 'EFI partition not mounted')
    with open('/run/pop-i915-repair.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        repair(args.action, os.uname().release)


if __name__ == '__main__':
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        sys.exit(f'Error: {error}')
