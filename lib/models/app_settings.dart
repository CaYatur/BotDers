import 'package:hive/hive.dart';

part 'app_settings.g.dart';

@HiveType(typeId: 2)
class AppSettings extends HiveObject {
  @HiveField(0)
  String adminPassword;

  AppSettings({
    this.adminPassword = '1234',
  });
}
