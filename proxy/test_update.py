import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

with patch.dict(os.environ, STATE_DIRECTORY='/unused'):
    from . import update


class SubscriptionSetup(unittest.TestCase):
    lan_https = {'ip_cidr': '192.168.100.0/24', 'port': 443, 'outbound': 'direct'}

    def setUp(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.config = root / 'config.json'
        subscription = root / 'subscription'
        subscription.write_text('https://example.invalid/subscription')
        subscription.chmod(0o600)
        self.remote = {
            'inbounds': [{'type': 'tun'}],
            'experimental': {'clash_api': {'external_controller': '0.0.0.0:9090'}},
            'dns': {'servers': [{'type': 'udp', 'tag': 'dns', 'server': '192.0.2.1'}]},
            'route': {'final': 'proxy', 'default_domain_resolver': 'dns', 'rule_set': [],
                      'rules': [{'ip_is_private': True, 'outbound': 'direct'}]},
            'outbounds': [
                {'type': 'direct', 'tag': 'direct'},
                {'type': 'selector', 'tag': 'proxy', 'outbounds': ['node']},
                {'type': 'anytls', 'tag': 'node', 'server': 'example.invalid', 'server_port': 443,
                 'password': 'dummy', 'tls': {'enabled': True, 'server_name': 'example.invalid'}},
            ],
        }
        self.enterContext(patch.multiple(update, CONFIG=self.config, STATE=root))
        self.enterContext(patch.object(sys, 'argv', ['update.py', '--apply']))
        self.enterContext(patch.object(update, 'fetch', return_value=self.remote))
        self.enterContext(patch.object(update.time, 'sleep'))
        self.run_command = self.enterContext(patch.object(update, 'run', return_value=b'inactive'))
        self.probe = self.enterContext(patch.object(update, 'probe'))

    def test_subscription_only_then_no_change(self):
        update.main()
        local = json.loads(self.config.read_bytes())
        self.assertEqual(self.config.stat().st_mode & 0o777, 0o600)
        self.assertEqual(local['inbounds'], [{'type': 'mixed', 'tag': 'mixed-in',
                                              'listen': '127.0.0.1', 'listen_port': 2081}])
        self.assertNotIn('external_controller', local['experimental']['clash_api'])
        self.assertEqual(local['outbounds'], self.remote['outbounds'])
        self.assertEqual(local['route']['rules'], [self.lan_https, *self.remote['route']['rules']])
        local['dns']['strategy'] = 'ipv4_only'
        self.config.write_text(json.dumps(local))
        before = self.config.stat().st_ino
        update.main()
        self.assertEqual(self.config.stat().st_ino, before)
        self.assertEqual(json.loads(self.config.read_bytes()), local)
        self.probe.assert_called_once()

    def test_tailscale_website_exception_preserves_process_and_control_routes(self):
        process = {'process_name': ['tailscale', 'tailscaled'], 'outbound': 'direct'}
        bypass = {'domain_suffix': ['ts.net', 'tailscale.com'], 'outbound': 'direct'}
        self.remote['route']['rules'] = [process, bypass]
        update.main()
        website = {'domain': ['tailscale.com', 'www.tailscale.com', 'wwwv2.tailscale.com'],
                   'outbound': 'proxy'}
        self.assertEqual(json.loads(self.config.read_bytes())['route']['rules'],
                         [self.lan_https, process, website, bypass])
        update.main()
        self.probe.assert_called_once()

    def test_update_adds_missing_rule_sets_once_and_keeps_local_sources(self):
        existing = {'type': 'remote', 'tag': 'geosite-cn', 'format': 'binary',
                    'url': 'https://example.invalid/cn.srs'}
        self.remote['route']['rule_set'] = [existing]
        exception = {'domain_suffix': 'github.com', 'outbound': 'proxy'}
        cn = {'clash_mode': 'Rule', 'rule_set': 'geosite-cn', 'outbound': 'direct'}
        fallback = self.remote['route']['rules'][0]
        self.remote['route']['rules'] = [exception, cn, fallback]
        update.main()
        self.assertEqual(json.loads(self.config.read_bytes())['route']['rules'],
                         [self.lan_https, exception, cn, fallback])
        domestic = {'type': 'remote', 'tag': 'sukka-domestic', 'format': 'source',
                    'url': 'https://example.invalid/domestic.json'}
        self.remote['route']['rule_set'] = [dict(existing, url='https://example.invalid/new.srs'), domestic]
        update.main()
        route = json.loads(self.config.read_bytes())['route']
        self.assertEqual(route['rule_set'], [existing, domestic])
        self.assertEqual(route['rules'], [self.lan_https, exception, dict(cn, rule_set='sukka-domestic'), cn, fallback])
        before = self.config.stat().st_ino
        update.main()
        self.assertEqual(self.config.stat().st_ino, before)

    def test_update_rejects_unsafe_rule_sets_before_reload(self):
        update.main()
        before = self.config.read_bytes()
        self.run_command.reset_mock()
        for source in [{'type': 'local', 'path': '/tmp/list'},
                       {'type': 'remote', 'url': 'http://example.invalid/list'},
                       {'type': 'remote', 'url': 'https://example.invalid/list', 'path': '/tmp/list'}]:
            with self.subTest(source=source):
                self.remote['route']['rule_set'] = [dict(source, tag='new')]
                with self.assertRaises(ValueError):
                    update.main()
                self.assertEqual(self.config.read_bytes(), before)
                self.run_command.assert_not_called()

    def test_failed_first_start_allows_retry(self):
        self.probe.side_effect = RuntimeError('offline')
        with self.assertRaises(RuntimeError):
            update.main()
        self.assertFalse(self.config.exists())
        self.run_command.assert_called_with(update.SYSTEMCTL, '--user', 'stop', 'sing-box.service')

    def test_invalid_subscription_never_starts_proxy(self):
        self.remote['route']['final'] = 'direct'
        with self.assertRaises(ValueError):
            update.main()
        self.assertFalse(self.config.exists())
        self.run_command.assert_not_called()
