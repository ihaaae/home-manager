import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import repair_i915 as repair

ADAPTER = 'AA:BB:CC:DD:EE:FF'
PEER = '01:02:03:04:05:06'


class PairingFilter(unittest.TestCase):
    def test_future_rebuild_excludes_new_peers_and_other_adapters(self):
        with tempfile.TemporaryDirectory() as directory:
            bluez = Path(directory) / 'bluetooth'
            other = '11:22:33:44:55:66'
            for path in [f'{ADAPTER}/{PEER}/info', f'{ADAPTER}/cache/{PEER}', f'{other}/{PEER}/info',
                         f'{ADAPTER}/{other}/info', f'{ADAPTER}/cache/{other}', f'{ADAPTER}/settings']:
                (bluez / path).parent.mkdir(parents=True, exist_ok=True)
                (bluez / path).touch()
            config = repair.settings(ADAPTER, PEER).decode().replace('/var/lib/bluetooth', str(bluez))
            removed = subprocess.check_output(['bash', '-e'], text=True, input=config + 'echo "$remove_items"\n')
            self.assertEqual(set(removed.split()), {str(bluez / other), str(bluez / ADAPTER / other),
                                                    str(bluez / ADAPTER / 'cache' / other)})


class BootImages(unittest.TestCase):
    def setUp(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        boot = root / 'boot'
        esp = boot / 'efi'
        prefix = '/EFI/Pop_OS-01234567-89ab-cdef-0123-456789abcdef'
        self.folder = esp / prefix.lstrip('/')
        self.folder.mkdir(parents=True)
        self.enterContext(patch.multiple(
            repair, BOOT=boot, ESP=esp, BACKUP=root / 'backup', CONFIG=root / 'i915.conf',
            BLUEZ=root / 'bluez', INPUT=root / 'input',
            ENTRY=esp / 'current.conf', RESCUE=esp / 'rescue.conf'))
        device = repair.INPUT / 'event0/device'
        (device / 'id').mkdir(parents=True)
        for field, value in [('name', 'Keychron K3 Max Keyboard'), ('id/bustype', '0005'),
                             ('id/vendor', '3434'), ('id/product', '0a38'), ('phys', ADAPTER.lower()), ('uniq', PEER)]:
            (device / field).write_text(value + '\n')
        self.info = repair.BLUEZ / ADAPTER / PEER / 'info'
        self.info.parent.mkdir(parents=True)
        self.info.write_text('Trusted=true\n[LongTermKey]\n')
        repair.ENTRY.write_text(f'title Pop!_OS\nlinux {prefix}/vmlinuz.efi\n'
                                f'initrd {prefix}/initrd.img\noptions rd.luks.uuid=test splash\n')
        (boot / 'vmlinuz-7.2').write_bytes(b'kernel')
        (self.folder / 'vmlinuz.efi').write_bytes(b'kernel')
        self.local = boot / 'initrd.img-7.2'
        self.efi = self.folder / 'initrd.img'
        (boot / 'initrd.img').symlink_to(self.local)
        drivers = ['dm-crypt', 'nvidia', 'nvidia-modeset', 'nvidia-drm', 'nvidia-uvm', 'xen_wdt']
        self.original = ('crypt\nlvm\nplymouth\netc/crypttab\nusr/bin/lvm\nusr/sbin/plymouthd\n'
                         'usr/lib/systemd/systemd-cryptsetup\n' + ''.join(
                             f'usr/lib/modules/7.2/kernel/{name}.ko.zst\n' for name in drivers))
        self.new = (self.original + 'bluetooth\ndbus\nusr/libexec/bluetooth/bluetoothd\n'
                    'etc/systemd/system/bluetooth.target.wants/bluetooth.service -> /lib/systemd/system/bluetooth.service\n'
                    'usr/lib/firmware/intel/ibt-1040-0041.sfi -> ibt-0040-0041.sfi\n'
                    'usr/lib/firmware/intel/ibt-1040-0041.ddc -> ibt-0040-0041.ddc\n'
                    f'var/lib/bluetooth/{ADAPTER}/{PEER}/info\n' + ''.join(
                        f'usr/lib/modules/7.2/kernel/{name}.ko.zst\n'
                        for name in ['i915', 'bluetooth', 'btusb', 'btintel', 'hid-generic', 'uhid']))
        self.local.write_text(self.original)
        self.efi.write_text(self.original)
        self.enterContext(patch('os.sync'))
        self.enterContext(patch('subprocess.check_output', side_effect=lambda args, **kw: args[1].read_text()))
        self.enterContext(patch('subprocess.run', side_effect=self.build))

    def build(self, args, *, check):
        config = (args[3] / 'i915.conf').read_text()
        self.assertIn('add_drivers+=" i915 "', config)
        self.assertIn('add_dracutmodules+=" bluetooth "', config)
        self.assertIn('force_drivers+=" uhid "', config)
        args[4].write_text(self.new)

    def assert_original(self):
        self.assertEqual(self.local.read_text(), self.original)
        self.assertEqual(self.efi.read_text(), self.original)
        for path in [repair.RESCUE, repair.CONFIG, repair.BACKUP, self.folder / 'before-i915.img',
                     self.folder / 'before-i915.efi']:
            self.assertFalse(path.exists())

    def test_trial_install_and_restore(self):
        repair.repair('check', '7.2')
        self.assert_original()
        repair.repair('apply', '7.2')
        self.info.unlink()  # Recovery must work even if pairing is lost.
        repair.repair('verify', '7.2')
        self.assertEqual(self.efi.read_text(), self.new)
        self.assertEqual((self.folder / 'before-i915.img').read_text(), self.original)
        self.assertIn('/before-i915.efi\n', repair.RESCUE.read_text())
        self.assertIn('/before-i915.img\noptions rd.luks.uuid=test splash', repair.RESCUE.read_text())
        with self.assertRaises(RuntimeError):
            repair.repair('apply', '7.2')
        repair.repair('rollback', '7.2')
        self.assert_original()

    def test_failed_efi_write_restores_local_image(self):
        publish = repair.publish

        def fail(source, target):
            if target == self.efi:
                self.assertEqual(self.local.read_text(), self.new)
                raise OSError('EFI full')
            publish(source, target)

        with patch.object(repair, 'publish', fail), self.assertRaisesRegex(OSError, 'EFI full'):
            repair.repair('apply', '7.2')
        self.assert_original()

    def test_incomplete_build_never_installed(self):
        candidate = self.new
        for missing in ['i915', 'systemd-cryptsetup', 'nvidia-drm', 'crypttab', 'dm-crypt',
                        'bluetoothd', 'uhid', 'btintel', 'ibt-1040-0041.sfi', 'bluetooth.service']:
            self.new = candidate.replace(missing, 'absent')
            with self.subTest(missing=missing), self.assertRaisesRegex(RuntimeError, missing):
                repair.repair('apply', '7.2')
            self.assert_original()

    def test_reject_untrusted_keyboard_and_unrelated_pairings(self):
        self.info.write_text('Trusted=false\n[LongTermKey]\n')
        with self.assertRaisesRegex(RuntimeError, 'trust'):
            repair.repair('apply', '7.2')
        self.info.write_text('Trusted=true\n[LongTermKey]\n')
        self.new += f'var/lib/bluetooth/{ADAPTER}/11:22:33:44:55:66/info\n'
        with self.assertRaisesRegex(RuntimeError, 'Unexpected Bluetooth'):
            repair.repair('apply', '7.2')
        self.assert_original()

    def test_refuse_changed_image_or_corrupt_backup(self):
        repair.repair('apply', '7.2')
        for path in [self.efi, repair.BACKUP / 'initrd.img']:
            contents = path.read_bytes()
            path.write_bytes(b'other')
            for action in ['verify', 'rollback']:
                with self.assertRaises(RuntimeError):
                    repair.repair(action, '7.2')
            self.assertEqual(path.read_bytes(), b'other')
            self.assertEqual(self.local.read_text(), self.new)
            path.write_bytes(contents)
