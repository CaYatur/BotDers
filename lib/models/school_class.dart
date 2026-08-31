import 'package:hive/hive.dart';

part 'school_class.g.dart';

@HiveType(typeId: 3)
class SchoolClass extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String name; // e.g. "5-A", "3-B"

  SchoolClass({
    required this.id,
    required this.name,
  });
}
