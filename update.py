import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

CONFIG = Path.home() / '.config/sing-box/config.json'
STATE = Path(os.environ['STATE_DIRECTORY'])
SYSTEMCTL = '/usr/bin/systemctl'
PROXY = 'http://127.0.0.1:2081'
NODES = {
    'hysteria2-bwh': ('BWH-HY2', 'hysteria2'),
    'anytls-bwh': ('BWH-AnyTLS', 'anytls'),
    'vmess-argo-bwh': ('BWH-Argo', 'vmess'),
    'hysteria2-racknerd': ('RN-HY2', 'hysteria2'),
    'anytls-racknerd': ('RN-AnyTLS', 'anytls'),
    'vmess-argo-racknerd': ('RN-Argo', 'vmess'),
}


def run(*args, data=None):
    return subprocess.run(args, input=data, check=True, capture_output=True, timeout=65).stdout


def fetch(url):
    if not url.startswith('https://') or any(c.isspace() or c in '"\\' for c in url):
        raise ValueError('invalid subscription URL')
    # Keep the private URL out of process arguments and journal messages.
    raw = run('curl', '-qfsS', '--proto', '=https', '--noproxy', '*',
              '--max-time', '45', '--max-filesize', '2097152', '--config', '-',
              data=f'url = "{url}"\n'.encode())
    return json.loads(raw)['outbounds']


def node(nodes, tag, protocol):
    match, = [n for n in nodes if n.get('tag') == tag]
    if match['type'] != protocol:
        raise ValueError('unexpected protocol')
    return match


def merge(config, remote):
    inbound, = config['inbounds']
    if (inbound['type'], inbound['listen'], inbound['listen_port']) != ('mixed', '127.0.0.1', 2081):
        raise ValueError('unexpected local listener')
    changed = []
    for tag, (source, protocol) in NODES.items():
        local = node(config['outbounds'], tag, protocol)
        new = node(remote, source, protocol)
        if new['tls']['server_name'] != local['tls']['server_name']:
            raise ValueError('TLS identity changed')
        fields = ('server', 'server_port', 'uuid' if protocol == 'vmess' else 'password')
        for key in fields:
            value = new[key]
            if not value or type(value) is not type(local[key]):
                raise ValueError('invalid node value')
            if value != local[key]:
                local[key] = value
                changed.append(tag + '.' + key)
    return changed


def check(path):
    run('sing-box', 'check', '-D', str(STATE), '-c', str(path))


def replace(data):
    with tempfile.NamedTemporaryFile(dir=CONFIG.parent, delete_on_close=False) as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
        os.replace(f.name, CONFIG)


def probe():
    run(SYSTEMCTL, '--user', 'is-active', 'sing-box.service')
    code = run('curl', '-qfsS', '--proxy', PROXY, '--noproxy', '',
               '--max-time', '10', '-o', '/dev/null', '-w', '%{http_code}',
               'https://www.gstatic.com/generate_204')
    if code != b'204':
        raise RuntimeError('proxy check failed')


def deploy(original, candidate):
    probe()
    if CONFIG.read_bytes() != original:
        raise RuntimeError('concurrent edit')
    backup = STATE / f'config-{time.time_ns()}.bak'
    backup.write_bytes(original)
    replace(candidate)
    try:
        run(SYSTEMCTL, '--user', 'reload', 'sing-box.service')
        time.sleep(2)
        probe()
    except Exception:
        if CONFIG.read_bytes() == candidate:
            replace(original)
            run(SYSTEMCTL, '--user', 'restart', 'sing-box.service')
            print('Restored previous configuration.', flush=True)
        raise
    for old in sorted(STATE.glob('config-*.bak'))[:-5]:
        old.unlink()


def main():
    dry = sys.argv[1:] == ['--check-only']
    if not dry and sys.argv[1:] != ['--apply']:
        raise SystemExit('Specify --check-only or --apply')
    url = CONFIG.with_name('subscription').read_text().strip()
    original = CONFIG.read_bytes()
    config = json.loads(original)
    changed = merge(config, fetch(url))
    candidate = json.dumps(config, ensure_ascii=False, indent=2).encode() + b'\n'
    with tempfile.NamedTemporaryFile(suffix='.json') as f:
        f.write(candidate)
        f.flush()
        check(f.name)
    print('Validated six nodes. Changes:', ', '.join(changed) or 'none', flush=True)
    if changed and not dry:
        deploy(original, candidate)
        print('Updated and verified.', flush=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        print('Update failed:', type(exc).__name__, file=sys.stderr)
        sys.exit(1)
