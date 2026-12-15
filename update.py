import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

CONFIG = Path.home() / '.config/sing-box/config.json'
STATE = Path(os.environ['STATE_DIRECTORY'])
SYSTEMCTL = '/usr/bin/systemctl'
PROXY = 'http://127.0.0.1:2081'
# sing-box caches selector choices by tag. Keep existing local names on upgrades.
LEGACY_TAGS = {
    'BWH-HY2': 'hysteria2-bwh',
    'BWH-AnyTLS': 'anytls-bwh',
    'BWH-Argo': 'vmess-argo-bwh',
    'RN-HY2': 'hysteria2-racknerd',
    'RN-AnyTLS': 'anytls-racknerd',
    'RN-Argo': 'vmess-argo-racknerd',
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
    return json.loads(raw)


def validate_node(node, previous):
    if previous and node['type'] != previous['type']:
        raise ValueError('node protocol changed')
    if node['type'] in ('selector', 'urltest', 'direct'):
        return
    if node['type'] not in ('hysteria2', 'anytls', 'vmess', 'vless'):
        raise ValueError('unexpected protocol')
    tls = node['tls']
    if not tls['enabled'] or tls.get('insecure') or tls.get('certificate_path'):
        raise ValueError('expected verified TLS')
    if node['type'] == 'hysteria2' and not tls.get('certificate'):
        raise ValueError('missing embedded certificate')
    if previous and tls['server_name'] != previous['tls']['server_name']:
        raise ValueError('node identity changed')
    auth = 'uuid' if node['type'] in ('vmess', 'vless') else 'password'
    if not node['server'] or not node['server_port'] or not node[auth]:
        raise ValueError('incomplete node')


def merge(config, remote):
    inbound, = config['inbounds']
    if (inbound['type'], inbound['listen'], inbound['listen_port']) != ('mixed', '127.0.0.1', 2081):
        raise ValueError('unexpected local listener')
    local = {n['tag']: n for n in config['outbounds']}
    aliases = {k: v for k, v in LEGACY_TAGS.items() if v in local and k not in local}

    def translate(value):
        result = value.copy()
        for key in ('tag', 'default', 'outbound', 'detour'):
            if key in result:
                result[key] = aliases.get(result[key], result[key])
        if 'outbounds' in result:
            result['outbounds'] = [aliases.get(t, t) for t in result['outbounds']]
        if 'rules' in result:
            result['rules'] = [translate(rule) for rule in result['rules']]
        return result

    nodes = [translate(n) for n in remote['outbounds']]
    rules = [translate(rule) for rule in remote['route']['rules']]
    tags = {n['tag'] for n in nodes}
    if not rules or len(tags) != len(nodes) or not any('server' in n for n in nodes):
        raise ValueError('incomplete subscription')
    if not any(n['type'] == 'selector' and n['tag'] == config['route']['final'] for n in nodes):
        raise ValueError('missing local selector')
    for node in nodes:
        previous = local.get(node['tag'])
        validate_node(node, previous)
        if node['type'] == 'selector' and previous and previous.get('default') in node['outbounds']:
            node['default'] = previous['default']

    changed = []
    if nodes != config['outbounds']:
        config['outbounds'] = nodes
        changed.append('outbounds')
    if rules != config['route']['rules']:
        config['route']['rules'] = rules
        changed.append('route.rules')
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
    print('Validated subscription. Changes:', ', '.join(changed) or 'none', flush=True)
    if changed and not dry:
        deploy(original, candidate)
        print('Updated and verified.', flush=True)


if __name__ == '__main__':
    try:
        main()
    except (OSError, subprocess.SubprocessError, ValueError, TypeError, LookupError,
            AttributeError, RuntimeError, OverflowError) as exc:
        # Do not expose subscription contents in the systemd journal.
        raise SystemExit(f'Update failed: {type(exc).__name__}') from None
