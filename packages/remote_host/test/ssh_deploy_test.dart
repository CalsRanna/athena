import 'package:athena_remote_host/athena_remote_host.dart';
import 'package:test/test.dart';

void main() {
  test('builds SSH local port forwarding arguments', () {
    final args = buildSshTunnelArgs(
      target: const SshTarget(
        host: 'dev.example.com',
        user: 'cals',
        port: 2222,
      ),
      localPort: 4567,
      remotePort: 4567,
    );
    expect(args, [
      '-N',
      '-o',
      'ExitOnForwardFailure=yes',
      '-p',
      '2222',
      '-L',
      '4567:127.0.0.1:4567',
      'cals@dev.example.com',
    ]);
    expect(
      buildSshTunnelArgs(
        target: const SshTarget(host: 'box'),
        localPort: 4600,
        remotePort: 4567,
        exitOnForwardFailure: false,
      ),
      ['-N', '-L', '4600:127.0.0.1:4567', 'box'],
    );
  });
}
