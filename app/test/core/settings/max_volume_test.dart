import 'package:flutter_test/flutter_test.dart';
import 'package:gpi_player/core/settings/max_volume.dart';

void main() {
  test('a stored value shows as the closest choice', () {
    expect(MaxVolume.byPercent(null), MaxVolume.percent70);
    expect(MaxVolume.byPercent(70), MaxVolume.percent70);
    expect(MaxVolume.byPercent(10), MaxVolume.percent40);
    expect(MaxVolume.byPercent(73), MaxVolume.percent70);
    expect(MaxVolume.byPercent(100), MaxVolume.percent100);
    expect(MaxVolume.percent40.label, '40 %');
  });
}
