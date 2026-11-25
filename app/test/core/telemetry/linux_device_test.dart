import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/telemetry/faro_setup.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('linux_device'));
  tearDown(() => root.deleteSync(recursive: true));

  void write(String path, String text) => File('${root.path}$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  test('reads a Pi Zero 2 W on Debian trixie', () {
    write('/proc/device-tree/model', 'Raspberry Pi Zero 2 W Rev 1.0\x00');
    write(
      '/proc/device-tree/compatible',
      'raspberrypi,model-zero-2-w\x00brcm,bcm2837\x00',
    );
    write('/proc/sys/kernel/osrelease', '6.18.60+rpt-rpi-v8\n');
    write(
      '/etc/os-release',
      'PRETTY_NAME="Debian GNU/Linux 13 (trixie)"\n'
          'NAME="Debian GNU/Linux"\nVERSION_ID="13"\nID=debian\n',
    );

    final device = LinuxDevice.read(root: root.path)!;

    expect(device.manufacturer, 'Raspberry Pi');
    expect(device.modelIdentifier, 'raspberrypi,model-zero-2-w');
    expect(device.modelName, 'Raspberry Pi Zero 2 W Rev 1.0');
    expect(device.osName, 'Debian GNU/Linux');
    expect(device.osVersion, '13');
    expect(
      device.osDetail,
      'Debian GNU/Linux 13 (trixie), kernel 6.18.60+rpt-rpi-v8',
    );
  });

  test('no device tree model: null', () {
    write('/etc/os-release', 'NAME=Debian\n');
    expect(LinuxDevice.read(root: root.path), isNull);
  });
}
