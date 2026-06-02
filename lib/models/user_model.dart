class UserModel {
  final String id;
  final String email;
  final String fullName;
  final String userType; // 'student' or 'staff'
  final String? profilePicUrl;
  final DateTime? birthday;
  final String? sex; // 'Male' or 'Female'
  final String? phoneNumber;
  final String? srCode; // For students
  final DateTime? startDate; // ADD THIS LINE

  final String? employeeNo; // For staff
  final double? locationLat;
  final double? locationLng;
  final String? locationAddress;
  final String? program; // For students
  final String? fieldOfWork; // For staff
  final bool isGsuite;
  final String? faceData;
  final String? campus;
  final int? age; // ADD THIS LINE
  final String?
  civilStatus; // 'Single', 'Married', 'Widowed', 'Divorced', 'Separated'

  UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.userType,
    this.profilePicUrl,
    this.birthday,
    this.sex,
    this.phoneNumber,
    this.srCode,
    this.employeeNo,
    this.locationLat,
    this.locationLng,
    this.locationAddress,
    this.program,
    this.campus,
    this.fieldOfWork,
    this.isGsuite = false,
    this.faceData,
    this.startDate, // ADD THIS LINE
    this.age, // ADD THIS LINE
    this.civilStatus,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'],
      email: json['email'],
      fullName: json['full_name'],
      userType: json['user_type'],
      profilePicUrl: json['profile_pic_url'],
      age: json['age'],
      birthday: json['birthday'] != null
          ? DateTime.parse(json['birthday'])
          : null,
      sex: json['sex'],
      phoneNumber: json['phone_number'],
      srCode: json['sr_code'],
      employeeNo: json['employee_no'],
      locationLat: json['location_lat']?.toDouble(),
      locationLng: json['location_lng']?.toDouble(),
      locationAddress: json['location_address'],
      program: json['program'],
      civilStatus: json['civil_status'],
      fieldOfWork: json['field_of_work'],
      isGsuite: json['is_gsuite'] ?? false,
      faceData: json['face_data'],
      campus: json['campus'],
      startDate:
          json['start_date'] !=
              null // ADD THESE LINES
          ? DateTime.parse(json['start_date'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'user_type': userType,
      'age': age,
      'profile_pic_url': profilePicUrl,
      'birthday': birthday?.toIso8601String(),
      'sex': sex,
      'phone_number': phoneNumber,
      'sr_code': srCode,
      'employee_no': employeeNo,
      'location_lat': locationLat,
      'location_lng': locationLng,
      'location_address': locationAddress,
      'program': program,
      'field_of_work': fieldOfWork,
      'is_gsuite': isGsuite,
      'face_data': faceData,
      'civil_status': civilStatus,
      'campus': campus,
      'start_date': startDate?.toIso8601String().split('T')[0], // ADD THIS LINE
    };
  }
}
