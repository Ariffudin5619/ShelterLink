/// App-wide constants including user roles, routes, and configuration values.
class AppConstants {
  // User Roles - Single source of truth
  static const String roleAdmin = 'admin';
  static const String roleOfficer = 'officer';
  static const String roleShelterManager = 'shelter_manager';
  static const String rolePublic = 'public';

  // All valid management roles (non-public)
  static const List<String> managementRoles = [
    roleAdmin,
    roleOfficer,
    roleShelterManager,
  ];

  // Dashboard routes for each role
  static const Map<String, String> roleDashboardRoutes = {
    roleAdmin: '/adminDashboard',
    roleOfficer: '/officerDashboard',
    roleShelterManager: '/shelterManagerDashboard',
    rolePublic: '/',
  };

  // Firestore collections
  static const String collectionUsers = 'users';
  static const String collectionShelters = 'shelters';
  static const String collectionOccupants = 'occupants';
  static const String collectionNeeds = 'needs';
  static const String collectionResources = 'resources';
  static const String collectionReports = 'reports';
  static const String collectionActivityLogs = 'activity_logs';

  // Firestore field names
  static const String fieldRole = 'role';
  static const String fieldEmail = 'email';
  static const String fieldIsSuspended = 'isSuspended';
  static const String fieldAccountStatus = 'accountStatus';
  static const String fieldEmailVerified = 'emailVerified';
  static const String fieldManagerId = 'managerId';

  // Account status values
  static const String statusSuspended = 'suspended';
  static const String statusActive = 'active';

  // Notification topics
  static const String notificationTopic = 'flood_alerts';
}
