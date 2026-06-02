import 'package:flutter/material.dart';

// BORROWING APPLICATION MODEL
class BorrowingApplicationModel {
  final int id;
  final String userId;
  final String applicationType;
  final String? controlNumber;
  final String lastName;
  final String firstName;
  final String srCode;
  final String gender;
  final String phoneNumber;
  final DateTime dateOfBirth;
  final String presentAddress;
  final double? distanceFromCampus;
  final double? gwaLastSemester;
  final String? extracurricular;
  final double? monthlyFamilyIncome;
  final String? eSignatureUrl;
  final String? applicationPdfUrl;
  final String status;
  final int? medicalAppointmentId;
  final String? medicalStatus;

  final String? adminNotes;
  final String? rejectionReason; // Added rejection_reason field
  final DateTime? reviewedAt;

  final String? sdoSignatureUrl;
  final String? sdoSignatoryName;
  final DateTime? sdoApprovalDate;
  final String? sdoRemarks;
  final String? viceSignatureUrl;
  final String? viceSignatoryName;
  final DateTime? viceApprovalDate;

  final String? chancellorSignatureUrl;
  final String? chancellorSignatoryName;
  final DateTime? chancellorApprovalDate;
  final String? chancellorRemarks;
  final int? rank;
  final double? weightedScore;
  final DateTime? releasedAt;
  final String? releasedBy;
  final String? gsoOfficerName;
  final String? gsoSignatureUrl;
  final String? gsoReleaseRemarks;
  final int? assignedBikeId;
  final String? assignedBikeNumber;

  // Add these after the GSO fields
  final String? physicianName;
  final String? physicianLicenseNumber;
  final String? physicianSignatureUrl;
  final DateTime? examinationDate;
  final String? medicalRemarks;
  final bool? isFitToUseBike;

  final bool? reassessmentRequested;
  final DateTime? reassessmentRequestDate;
  final bool? reassessmentApproved;
  final String? reassessmentReviewedBy;
  final DateTime? reassessmentReviewedAt;
  final String? reassessmentRemarks;

  final DateTime? semesterStart;
  final DateTime? semesterEnd;
  final DateTime createdAt;
  final DateTime updatedAt;

  BorrowingApplicationModel({
    required this.id,
    required this.userId,
    this.applicationType = 'semestral',
    this.controlNumber,
    required this.lastName,
    required this.firstName,
    required this.srCode,
    required this.gender,
    required this.phoneNumber,
    required this.dateOfBirth,
    required this.presentAddress,
    this.distanceFromCampus,
    this.gwaLastSemester,
    this.extracurricular,
    this.monthlyFamilyIncome,

    this.eSignatureUrl,
    this.applicationPdfUrl,
    required this.status,

    this.sdoSignatureUrl,
    this.sdoSignatoryName,
    this.sdoApprovalDate,
    this.sdoRemarks,
    this.viceSignatureUrl,
    this.viceSignatoryName,
    this.viceApprovalDate,

    this.chancellorSignatureUrl,
    this.chancellorSignatoryName,
    this.chancellorApprovalDate,
    this.chancellorRemarks,
    this.rank,
    this.weightedScore,
    this.releasedAt,
    this.releasedBy,
    this.gsoOfficerName,
    this.gsoSignatureUrl,
    this.gsoReleaseRemarks,
    this.assignedBikeId,
    this.assignedBikeNumber,

    // In constructor
    this.physicianName,
    this.physicianLicenseNumber,
    this.physicianSignatureUrl,
    this.examinationDate,
    this.medicalRemarks,
    this.isFitToUseBike,

    this.reassessmentRequested,
    this.reassessmentRequestDate,
    this.reassessmentApproved,
    this.reassessmentReviewedBy,
    this.reassessmentReviewedAt,
    this.reassessmentRemarks,

    this.medicalAppointmentId,
    this.medicalStatus,
    this.adminNotes,
    this.rejectionReason, // Added to constructor
    this.reviewedAt,
    this.semesterStart,
    this.semesterEnd,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BorrowingApplicationModel.fromJson(Map<String, dynamic> json) {
    return BorrowingApplicationModel(
      id: json['id'] as int,
      userId: json['user_id'] as String,
      applicationType: json['application_type'] ?? 'semestral',
      controlNumber: json['control_number'] as String?,
      lastName: json['last_name'] as String,
      firstName: json['first_name'] as String,
      srCode: json['sr_code'] as String,
      gender: json['gender'] as String,
      phoneNumber: json['phone_number'] as String,
      dateOfBirth: DateTime.parse(json['date_of_birth'] as String),
      presentAddress: json['present_address'] as String,
      distanceFromCampus: json['distance_from_campus'] != null
          ? (json['distance_from_campus'] as num).toDouble()
          : null,
      gwaLastSemester: json['gwa_last_semester'] != null
          ? (json['gwa_last_semester'] as num).toDouble()
          : null,
      extracurricular: json['extracurricular'] as String?,
      monthlyFamilyIncome: json['monthly_family_income'] != null
          ? (json['monthly_family_income'] as num).toDouble()
          : null,

      eSignatureUrl: json['e_signature_url'] as String?,
      applicationPdfUrl: json['application_pdf_url'] as String?,
      status: json['status'] as String,

      sdoSignatureUrl: json['sdo_signature_url'] as String?,
      sdoSignatoryName: json['sdo_signatory_name'] as String?,
      sdoApprovalDate: json['sdo_approval_date'] != null
          ? DateTime.parse(json['sdo_approval_date'] as String)
          : null,
      sdoRemarks: json['sdo_remarks'] as String?,
      viceSignatureUrl: json['vice_signature_url'] as String?,
      viceSignatoryName: json['vice_signatory_name'] as String?,
      viceApprovalDate: json['vice_approval_date'] != null
          ? DateTime.parse(json['vice_approval_date'] as String)
          : null,

      chancellorSignatureUrl: json['chancellor_signature_url'] as String?,
      chancellorSignatoryName: json['chancellor_signatory_name'] as String?,
      chancellorApprovalDate: json['chancellor_approval_date'] != null
          ? DateTime.parse(json['chancellor_approval_date'] as String)
          : null,
      chancellorRemarks: json['chancellor_remarks'] as String?,
      rank: json['rank'] as int?,
      weightedScore: json['weighted_score'] != null
          ? (json['weighted_score'] as num).toDouble()
          : null,
      releasedAt: json['released_at'] != null
          ? DateTime.parse(json['released_at'] as String)
          : null,
      releasedBy: json['released_by'] as String?,
      gsoOfficerName: json['gso_officer_name'] as String?,
      gsoSignatureUrl: json['gso_signature_url'] as String?,
      gsoReleaseRemarks: json['gso_release_remarks'] as String?,
      assignedBikeId: json['assigned_bike_id'] as int?,
      assignedBikeNumber: json['assigned_bike_number'] as String?,

      // In fromJson
      physicianName: json['physician_name'] as String?,
      physicianLicenseNumber: json['physician_license_number'] as String?,
      physicianSignatureUrl: json['physician_signature_url'] as String?,
      examinationDate: json['examination_date'] != null
          ? DateTime.parse(json['examination_date'] as String)
          : null,
      medicalRemarks: json['medical_remarks'] as String?,
      isFitToUseBike: json['is_fit_to_use_bike'] as bool?,

      reassessmentRequested: json['reassessment_requested'] as bool?,
      reassessmentRequestDate: json['reassessment_request_date'] != null
          ? DateTime.parse(json['reassessment_request_date'] as String)
          : null,
      reassessmentApproved: json['reassessment_approved'] as bool?,
      reassessmentReviewedBy: json['reassessment_reviewed_by'] as String?,
      reassessmentReviewedAt: json['reassessment_reviewed_at'] != null
          ? DateTime.parse(json['reassessment_reviewed_at'] as String)
          : null,
      reassessmentRemarks: json['reassessment_remarks'] as String?,

      medicalAppointmentId: json['medical_appointment_id'] as int?,
      medicalStatus: json['medical_status'] as String?,
      adminNotes: json['admin_notes'] as String?,
      rejectionReason:
          json['rejection_reason'] as String?, // Added fromJson mapping
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.parse(json['reviewed_at'] as String)
          : null,
      semesterStart: json['semester_start'] != null
          ? DateTime.parse(json['semester_start'] as String)
          : null,
      semesterEnd: json['semester_end'] != null
          ? DateTime.parse(json['semester_end'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'application_type': applicationType,
      'control_number': controlNumber,
      'last_name': lastName,
      'first_name': firstName,
      'sr_code': srCode,
      'gender': gender,
      'phone_number': phoneNumber,
      'date_of_birth': dateOfBirth.toIso8601String(),
      'present_address': presentAddress,
      'distance_from_campus': distanceFromCampus,
      'gwa_last_semester': gwaLastSemester,
      'extracurricular': extracurricular,
      'monthly_family_income': monthlyFamilyIncome,
      'e_signature_url': eSignatureUrl,
      'application_pdf_url': applicationPdfUrl,
      'status': status,
      'medical_appointment_id': medicalAppointmentId,
      'medical_status': medicalStatus,
      'admin_notes': adminNotes,
      'rejection_reason': rejectionReason, // Added toJson mapping
      // In toJson
      'physician_name': physicianName,
      'physician_license_number': physicianLicenseNumber,
      'physician_signature_url': physicianSignatureUrl,
      'examination_date': examinationDate?.toIso8601String(),
      'medical_remarks': medicalRemarks,
      'is_fit_to_use_bike': isFitToUseBike,

      'reassessment_requested': reassessmentRequested,
      'reassessment_request_date': reassessmentRequestDate?.toIso8601String(),
      'reassessment_approved': reassessmentApproved,
      'reassessment_reviewed_by': reassessmentReviewedBy,
      'reassessment_reviewed_at': reassessmentReviewedAt?.toIso8601String(),
      'reassessment_remarks': reassessmentRemarks,

      'sdo_signature_url': sdoSignatureUrl,
      'sdo_signatory_name': sdoSignatoryName,
      'sdo_approval_date': sdoApprovalDate?.toIso8601String(),
      'sdo_remarks': sdoRemarks,
      'vice_signature_url': viceSignatureUrl,
      'vice_signatory_name': viceSignatoryName,
      'vice_approval_date': viceApprovalDate?.toIso8601String(),

      'chancellor_signature_url': chancellorSignatureUrl,
      'chancellor_signatory_name': chancellorSignatoryName,
      'chancellor_approval_date': chancellorApprovalDate?.toIso8601String(),
      'chancellor_remarks': chancellorRemarks,
      'rank': rank,
      'weighted_score': weightedScore,
      'released_at': releasedAt?.toIso8601String(),
      'released_by': releasedBy,
      'gso_officer_name': gsoOfficerName,
      'gso_signature_url': gsoSignatureUrl,
      'gso_release_remarks': gsoReleaseRemarks,
      'assigned_bike_id': assignedBikeId,
      'assigned_bike_number': assignedBikeNumber,

      'reviewed_at': reviewedAt?.toIso8601String(),
      'semester_start': semesterStart?.toIso8601String(),
      'semester_end': semesterEnd?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  String getStatusText() {
    switch (status) {
      case 'pending_sdo':
        return 'Application Submitted - Pending SDO Review';
      case 'for_ranking':
        return 'Eligibility Review - Under Ranking';
      case 'for_appointment':
        return 'Book Medical Appointment';
      case 'medical_scheduled':
        return 'Medical Appointment Scheduled';
      case 'fit_to_use':
        return 'Medical Cleared - Awaiting Chancellor Approval';
      case 'for_release':
        return 'Chancellor Approved - Preparing for Release';
      case 'approved':
        return 'Approved - Ready to Collect Bike';

      case 'rejected_sdo':
        return 'Not Approved by Sustainable Development Office';
      case 'rejected_vice':
        return 'Not Approved by Vice Chancellor Office';
      case 'rejected_health':
        return 'Not Approved by Health Services';
      case 'rejected_chancellor':
        return 'Not Approved by Chancellor Office';

      case 'active':
        return 'Active Borrower';
      case 'completed':
        return 'Semester Completed';
      case 'ride_completed':
        return 'Ride Completed';
      case 'cancelled':
        return 'Application Cancelled';
      default:
        return status;
    }
  }

  Color getStatusColor() {
    switch (status) {
      case 'approved':
        return Colors.green;
      case 'active':
        return Colors.green.shade700;
      case 'pending_sdo':
        return Colors.orange.shade300;
      case 'for_ranking':
        return Colors.orange.shade500;
      case 'for_appointment':
        return Colors.blue.shade500;
      case 'medical_scheduled':
        return Colors.blue.shade700;
      case 'fit_to_use':
        return Colors.lightGreen;
      case 'for_release':
        return Colors.lightGreen.shade700;

      case 'rejected_sdo':
        return Colors.red;
      case 'rejected_vice':
        return Colors.red;
      case 'rejected_health':
        return Colors.red;
      case 'rejected_chancellor':
        return Colors.red;

      case 'cancelled':
        return Colors.red;
      case 'completed':
      case 'ride_completed':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  // Helper method to get the current admin role handling the application
  String getCurrentHandlingRole() {
    switch (status) {
      case 'pending_sdo':
        return 'SDO (Student Development Office)';
      case 'for_ranking':
        return 'VICE (Vice Chancellor)';
      case 'for_appointment':
        return 'Student Action Required';
      case 'medical_scheduled':
        return 'HEALTH (Health Services)';
      case 'fit_to_use':
        return 'CHANCELLOR (Office of the Chancellor)';
      case 'for_release':
        return 'GSO (General Services Office)';
      case 'approved':
        return 'Ready for Collection';
      case 'active':
        return 'In Use';
      case 'ride_completed':
        return 'Completed';
      default:
        return 'Processing';
    }
  }

  // Helper method to format income for display
  String get formattedIncome {
    if (monthlyFamilyIncome == null) return 'N/A';
    return '₱${monthlyFamilyIncome!.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')}';
  }

  // Helper method to format distance for display
  String get formattedDistance {
    if (distanceFromCampus == null) return 'N/A';
    return '${distanceFromCampus!.toStringAsFixed(1)} km';
  }

  // Helper method to check if application is rejected
  bool get isRejected {
    return status == 'rejected_sdo' ||
        status == 'rejected_vice' ||
        status == 'rejected_health' ||
        status == 'rejected_chancellor';
  }
}
