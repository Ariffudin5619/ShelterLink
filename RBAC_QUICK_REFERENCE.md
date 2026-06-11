# RBAC Quick Reference Guide

## For Developers

### Import AppConstants
```dart
import 'package:drc/constants/app_constants.dart';
```

### Common Use Cases

#### 1. Get Dashboard Route for a Role
```dart
final route = AppConstants.roleDashboardRoutes[role];
// Output: '/admin', '/adminDashboard', '/officerDashboard', etc.
```

#### 2. Check if Role is Management Role
```dart
if (AppConstants.managementRoles.contains(role)) {
  // User can access management features
}
```

#### 3. Use AppConstants for Role Values
```dart
// Instead of: if (role == 'admin')
// Do:
if (role == AppConstants.roleAdmin) { ... }

// Or for case-insensitive:
if (role.toLowerCase() == AppConstants.roleAdmin) { ... }
```

#### 4. Get All Valid Roles
```dart
final allRoles = [
  AppConstants.roleAdmin,
  AppConstants.roleOfficer,
  AppConstants.roleShelterManager,
  AppConstants.rolePublic,
];
```

---

## For DevOps / Firebase

### Firestore Security Rules

**Critical**: The rules file is at `/firestore.rules`

Key functions:
- `isAdmin(uid)` - checks if user is admin
- `isOfficer(uid)` - checks if user is officer
- `isShelterManager(uid)` - checks if user is shelter manager
- `isManagementRole(uid)` - checks for any management role
- `isNotSuspended(uid)` - checks if user is not suspended

Example rule:
```javascript
allow read: if request.auth != null && (
  isAdmin(request.auth.uid) ||
  request.auth.uid == userId ||
  isManagementRole(request.auth.uid)
);
```

---

## For QA / Testing

### Required Firestore Data Structure

Each user must have a document at `/users/{uid}`:
```json
{
  "uid": "user-123",
  "email": "user@example.com",
  "role": "admin",  // Must be: admin, officer, shelter_manager, or public
  "isSuspended": false,
  "accountStatus": "active",
  "emailVerified": true,
  "displayName": "John Doe"
}
```

### Test Data Setup

**Admin User**:
- role: `admin`
- isSuspended: `false`

**Officer User**:
- role: `officer`
- isSuspended: `false`

**Shelter Manager User**:
- role: `shelter_manager`
- isSuspended: `false`

**Public User**:
- role: `public`
- isSuspended: `false`

### Debugging in Firebase Console

1. **View User Roles**: Go to `Cloud Firestore > users > {userId}`
2. **Change Role**: Click edit and change the `role` field
3. **Suspend User**: Set `isSuspended: true` or `accountStatus: suspended`
4. **Monitor Changes**: Watch the app in real-time to see immediate updates

---

## Known Limitations

1. **Offline Role Changes**: If user is offline when role changes, they won't see the change until they reconnect
2. **Cache Expiry**: Cached roles expire only when role listener detects a change
3. **Role Hierarchy**: Current system doesn't support role hierarchy (no "super-admin" above admin)

---

## Rollback Instructions

If you need to revert the changes:

1. **Keep the constants file**: `lib/constants/app_constants.dart` (backwards compatible)
2. **Revert RoleService**: Use the simpler version without listeners
3. **Revert RoleGate**: Use the simpler version without real-time updates
4. **Revert Firestore Rules**: Use the original version without case-insensitive functions

All changes are independent and can be rolled back individually.

---

## Performance Metrics

**Memory Usage**: ~2 listeners per logged-in user = ~50KB overhead
**Firestore Reads**: 
- 1 read on login
- 1 read per real-time role change
- Minimal overhead for caching

**Network**: Real-time listeners use minimal bandwidth (events only)

---

## Security Checklist

- [x] Roles are compared case-insensitively
- [x] Users can only read their own role
- [x] Admins can read all user roles
- [x] Role changes only allowed server-side
- [x] Suspension immediately signs out user
- [x] All role-gated routes use RoleGate widget

---

## Getting Help

**Logs to check**:
```
# In Flutter DevTools or Android Studio Logcat, search for:
- "RoleService" - role-related operations
- "RoleGate" - access control decisions
- "SignIn:" - login flow
- "authStateChanges" - auth state changes
```

**Common Log Patterns**:
- Login successful: `routing user to dashboard route=/...`
- Role change: `role changed for uid=..., new role=...`
- Access denied: `access denied, user role=..., allowedRoles=[...]`
- Suspension: `user suspended, signing out`
