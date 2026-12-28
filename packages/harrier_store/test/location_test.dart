import 'package:harrier_store/harrier_store.dart';
import 'package:test/test.dart';

void main() {
  test('HARRIER_HOME wins over the home folder', () {
    expect(harrierHome({'HARRIER_HOME': '/data/harrier', 'HOME': '/home/me'}), '/data/harrier');
    expect(harrierHome({'HARRIER_HOME': '', 'HOME': '/home/me'}), '/home/me/.harrier');
    expect(databasePathIn('/data/harrier'), '/data/harrier/harrier.db');
  }, testOn: '!windows');

  test('explains when there is no home folder', () {
    expect(() => harrierHome({}), throwsStateError);
  });
}
