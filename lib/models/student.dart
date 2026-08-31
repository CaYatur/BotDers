import 'package:hive/hive.dart';

part 'student.g.dart';

@HiveType(typeId: 0)
class Student extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String firstName;

  @HiveField(2)
  String lastName;

  @HiveField(3)
  String classId; // references SchoolClass.id

  Student({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.classId,
  });

  String get fullName => '$firstName $lastName';
}
