import 'package:bhet/core/config/app_config.dart';
import 'package:bhet/core/config/flavor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which developer features each flavor has (lib/core/config/flavor.dart).
/// The flavor of a build is a compile-time constant, so these tests check
/// the rules for every flavor through the pure helpers.
void main() {
  test('tests run as the dev flavor (no --flavor, debug mode)', () {
    expect(Flavor.current, Flavor.dev);
    expect(kPaymentSimulator, isTrue);
    expect(kDevTools, isTrue);
  });

  test(
    'only dev and staging can simulate a payment; only dev has dev tools',
    () {
      expect(
        {for (final f in Flavor.values) f: f.hasPaymentSimulator},
        {Flavor.dev: true, Flavor.staging: true, Flavor.prod: false},
      );
      expect(
        {for (final f in Flavor.values) f: f.hasDevTools},
        {Flavor.dev: true, Flavor.staging: false, Flavor.prod: false},
      );
    },
  );

  group('Change server address', () {
    bool can(
      Flavor flavor, {
      bool debug = false,
      bool builtWithAddress = true,
      bool hasSavedAddress = false,
    }) => AppConfig.canChangeServerIn(
      flavor,
      debug: debug,
      builtWithAddress: builtWithAddress,
      hasSavedAddress: hasSavedAddress,
    );

    test('is never offered by staging or prod builds', () {
      for (final flavor in [Flavor.staging, Flavor.prod]) {
        expect(can(flavor, debug: true), isFalse);
        expect(can(flavor, builtWithAddress: false), isFalse);
        expect(can(flavor, hasSavedAddress: true), isFalse);
      }
    });

    test('dev: in debug, without a built-in address, or once one is saved', () {
      expect(can(Flavor.dev), isFalse);
      expect(can(Flavor.dev, debug: true), isTrue);
      expect(can(Flavor.dev, builtWithAddress: false), isTrue);
      expect(can(Flavor.dev, hasSavedAddress: true), isTrue);
    });
  });

  group('API address check', () {
    String? problem(String url, Flavor flavor) =>
        AppConfig.configurationProblemFor(url, flavor);

    test('dev accepts plain HTTP on the LAN', () {
      expect(problem('http://192.168.31.60:4000/api/v1', Flavor.dev), isNull);
    });

    test('staging and prod need HTTPS', () {
      for (final flavor in [Flavor.staging, Flavor.prod]) {
        expect(
          problem('http://192.168.31.60:4000/api/v1', flavor),
          allOf(
            contains('must use https'),
            contains('config/${flavor.name}.json'),
          ),
        );
        expect(problem('https://api.example.com/api/v1', flavor), isNull);
      }
    });

    test('rejects addresses that are not http(s) in every flavor', () {
      for (final flavor in Flavor.values) {
        expect(problem('ftp://x', flavor), contains('not a valid'));
      }
    });
  });
}
