import 'package:athena_core/athena_core.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips remote pairing offer and status', () {
    final offer = RemotePairingOffer.fromJson(
      const RemotePairingOffer(
        id: 'pair-1',
        code: '123456',
        url: 'http://192.168.1.5:4580/?pair=pair-1#key=abc',
        expiresAt: 5000,
      ).toJson(),
    );
    expect(offer.code, '123456');
    expect(offer.url, contains('#key='));

    final status = RemoteStatus.fromJson(
      RemoteStatus(
        running: true,
        url: 'http://192.168.1.5:4580',
        pairedConnections: 2,
        pairing: offer,
      ).toJson(),
    );
    expect(status.running, isTrue);
    expect(status.pairedConnections, 2);
    expect(status.pairing?.id, 'pair-1');

    const empty = RemoteStatus(
      running: false,
      url: null,
      pairedConnections: 0,
      pairing: null,
    );
    expect(RemoteStatus.fromJson(empty.toJson()).pairing, isNull);
    final configure = RemoteConfigureParams.fromJson(
      const RemoteConfigureParams(
        relayUrl: 'http://relay:4570',
        relayToken: 'secret',
      ).toJson(),
    );
    expect(configure.relayUrl, 'http://relay:4570');
    expect(configure.relayToken, 'secret');

    final target = SshTargetInfo.fromJson(
      const SshTargetInfo(
        id: 'ssh-1',
        name: '开发机',
        host: 'dev.example.com',
        user: 'cals',
        sshPort: 2222,
        localPort: 4600,
        remotePort: 4567,
        tunnelRunning: true,
        createdAt: 1,
      ).toJson(),
    );
    expect(target.tunnelRunning, isTrue);
    expect(target.sshPort, 2222);
    expect(
      SshTestResult.fromJson(
        const SshTestResult(ok: true, output: 'athena-ok').toJson(),
      ).ok,
      isTrue,
    );
    final tunnel = SshTunnelResult.fromJson(
      const SshTunnelResult(
        running: true,
        localPort: 4600,
        remotePort: 4567,
      ).toJson(),
    );
    expect(tunnel.localPort, 4600);
    final deployed = SshDeployResult.fromJson(
      const SshDeployResult(
        ok: true,
        output: 'athena-deployed',
        token: 't',
      ).toJson(),
    );
    expect(deployed.ok, isTrue);
    final withRepo = SshTargetCreateParams.fromJson(
      const SshTargetCreateParams(
        name: '开发机',
        host: 'dev',
        remoteRepoPath: '/opt/athena',
      ).toJson(),
    );
    expect(withRepo.remoteRepoPath, '/opt/athena');
  });
}
