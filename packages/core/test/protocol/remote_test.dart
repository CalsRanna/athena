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
  });
}
