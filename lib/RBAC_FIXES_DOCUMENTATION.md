# RBAC System - Comprehensive Fix Documentation

## Summary of Issues Fixed

This document describes all the fixes applied to resolve the role-based access control (RBAC) issues in the DRC Flutter app.

### Root Causes Identified

1. **Stale Role Cache**: The `RoleService` cached roles in memory but never invalidated the cache when roles changed in Firestore
2. **Missing Real-time Updates**: `RoleGate` widget loaded the role once and didn't listen for changes
3. **Incorrect Sign-in Routing**: Sign-in page defaulted to '/shelter_manager' for non-admin/officer roles
4. **No Global Role Change Detection**: The app didn't monitor when a user's role changed while logged in
5. **Hardcoded Role Values**: Role strings were scattered throughout the codebase instead of using constants

---

## Fixes Implemented

### 1. ✅ Created App Constants File (`lib/constants/app_constants.dart`)

**Purpose**: Single source of truth for all role-related constants

**Key Features**:
- Centralized role definitions: `admin`, `officer`, `shelter_manager`, `public`
- Role-to-dashboard routing map for automatic redirection
- Firestore collection and field names
- Account status values

**Usage**:
```dart
import 'package:drc/constants/app_constants.dart';

// Get dashboard route for a role
final route = AppConstants.roleDashboardRoutes[role];

// Check if role is management role
if (AppConstants.managementRoles.contains(role)) { ... }
```

---

### 2. ✅ Enhanced RoleService (`lib/services/role_service.dart`)

**Major Improvements**:

#### a) Dual-Mode Fetching
- **`fetchRole(user)`**: Always fetches fresh from Firestore (no cache)
- **`fetchRoleWithCache(user)`**: Uses cache when available for performance

#### b) Cache Management
- **`invalidateCache(uid)`**: Clears cache for a specific user
- **`invalidateAllCache()`**: Clears all cached roles
- Automatic cache invalidation when role changes

#### c) Real-time Role Change Listeners
```dart
// Set up real-time listener for role changes
RoleService.listenToRoleChanges(uid, (newRole) {
  // Called whenever role changes in Firestore
  print('Role changed to: $newRole');
});

// Cancel listener when done
RoleService.cancelRoleListener(uid);
```

#### d) Role Change Callbacks
```dart
// Register callback for role changes
RoleService.onRoleChange(uid, (newRole) {
  // Handle role change
});
```

#### e) Enhanced Helper Methods
- `isAdmin()`, `isOfficer()`, `isShelterManager()`
- `isManagementRole()` - checks for any management role
- `ensureAdmin()`, `ensureShelterManager()`

#### f) Comprehensive Debug Logging
Every method logs:
- User UID
- Role fetched/changed
- Cache operations
- Listener setup/teardown

---

### 3. ✅ Upgraded RoleGate Widget (`lib/widgets/role_gate.dart`)

**Key Enhancements**:

#### a) Real-time Role Change Detection
- Sets up listener via `RoleService.listenToRoleChanges()`
- Updates UI immediately when role changes
- Redirects user if they lose access

#### b) Automatic Suspension Detection
- Monitors user document for `isSuspended` field changes
- Signs out user and redirects to login if suspended
- Shows appropriate error message

#### c) Access Denied Handling
- Can redirect to fallback route instead of showing access denied screen
- Shows "Go to Home" button on access denied page
- Proper error messaging

#### d) Proper Listener Management
- Cancels listeners on disposal
- Prevents memory leaks

**Usage**:
```dart
RoleGate(
  allowedRoles: ['admin'],
  child: AdminDashboard(),
  deniedRoute: '/', // optional fallback route
)
```

---

### 4. ✅ Fixed Sign-in Page Routing (`lib/screens/sign_in_page.dart`)

**Before**:
```dart
if (resolvedRole == 'admin') {
  Navigator.pushReplacementNamed(context, '/admin');
} else if (resolvedRole == 'officer') {
  Navigator.pushReplacementNamed(context, '/officer');
} else {
  Navigator.pushReplacementNamed(context, '/shelter_manager'); // WRONG!
}
```

**After**:
```dart
// Use AppConstants.roleDashboardRoutes for routing
final dashboardRoute = AppConstants.roleDashboardRoutes[resolvedRole] ?? '/';
Navigator.pushReplacementNamed(context, dashboardRoute);
```

**Improvements**:
- Uses constants instead of hardcoded values
- Respects the correct dashboard for each role
- Public users redirected to landing page ('/')
- Better error handling and logging

---

### 5. ✅ Added Global Role Change Listener (`lib/main.dart`)

**Purpose**: Monitor role changes globally and handle redirects

**Implementation**:
- Enhanced `authStateChanges()` listener
- Sets up `RoleService.listenToRoleChanges()` for each user
- Handles suspension detection
- Disposes listeners on sign-out

**Features**:
- Detects when user's role changes while logged in
- Shows notification to user about role change
- Allows RoleGate to handle redirection automatically
- Properly cleans up on logout

---

### 6. ✅ Updated Landing Screen (`lib/screens/landing_screen.dart`)

**Improvements**:
- Uses `AppConstants.roleDashboardRoutes` for routing
- Better logging of auto-redirect decisions
- Checks against `managementRoles` list
- Respects the correct dashboard for each role

---

### 7. ✅ Enhanced Firestore Security Rules (`firestore.rules`)

**Key Improvements**:

#### a) Case-Insensitive Role Comparison
- Added `getUserRole()` helper function
- All role comparisons use `.lower()` for consistency
- Added `isOfficer()` function (was missing)

#### b) Robustness
- Added `isManagementRole()` helper (checks admin, officer, shelter_manager)
- Added `isNotSuspended()` function for better suspension checking
- Proper error handling in all rules

#### c) Critical Rule: Users Can Read Their Own Role
```javascript
match /users/{userId} {
  allow read: if request.auth != null && (
    isAdmin(request.auth.uid) ||
    request.auth.uid == userId ||  // ✅ CRITICAL: Users can read own role
    isManagementRole(request.auth.uid)
  );
  allow create, update, delete: if false; // ✅ Role changes only via server
}
```

---

## How the Fixed RBAC System Works

### Login Flow
```
1. User enters credentials
2. Sign-in page fetches role from Firestore (fresh, not cached)
3. Routes to correct dashboard based on role (admin → /adminDashboard, etc.)
4. Global role change listener is set up in main.dart
5. RoleGate on dashboard sets up real-time listener
```

### Role Change Flow (While User is Logged In)
```
1. Admin changes user's role in Firestore
2. Global listener in main.dart detects change
3. RoleGate detects change via RoleService.listenToRoleChanges()
4. If user loses access, RoleGate shows access denied and redirects
5. User sees notification about role change
6. No logout or app restart required
```

### Cache Invalidation Flow
```
1. User logs in (role fetched fresh from Firestore)
2. RoleService cache stores the role
3. Role change detected via listener
4. RoleService automatically invalidates cache for that user
5. Next fetch will get fresh data from Firestore
```

---

## Testing the RBAC System

### Test Case 1: Initial Login with Correct Dashboard
**Steps**:
1. Sign in as admin user
2. Expected: Redirected to `/adminDashboard`
3. Check console: Should see `SignIn: routing user to dashboard route=/adminDashboard`

**Variations**: Test with officer, shelter_manager, and public users

---

### Test Case 2: Real-time Role Change Detection
**Steps**:
1. Sign in as public user (on landing screen)
2. In Firestore Console, change user's role to `admin`
3. Expected: User stays logged in but sees notification
4. Navigate back to landing or wait for RoleGate check
5. Expected: Redirected to `/adminDashboard`

**Console Output Expected**:
```
main: role changed for uid=xxx, new role=admin
RoleGate: role changed for uid=xxx, new role=admin
```

---

### Test Case 3: Access Denial on Role Change
**Steps**:
1. Sign in as admin
2. On admin dashboard
3. In Firestore Console, change role to `public`
4. Expected: Access denied screen or automatic redirect to landing
5. Notification shown: "Your account role has changed..."

**Console Output Expected**:
```
RoleGate: role changed but user no longer has access
```

---

### Test Case 4: Suspension While Logged In
**Steps**:
1. Sign in successfully
2. In Firestore Console, set `isSuspended: true` or `accountStatus: suspended`
3. Expected: User signed out immediately
4. Notification shown: "Your account has been suspended..."
5. Redirected to login page

---

### Test Case 5: No Cache Staleness
**Steps**:
1. Sign in as public user
2. In Firestore Console, change role to `officer`
3. Immediately check app (within 1 second)
4. Expected: Detects new role and redirects to officer dashboard
5. Note: Cache is invalidated before showing new role

---

### Test Case 6: Multiple Role Changes
**Steps**:
1. Sign in as public user
2. Change to admin (should redirect to admin dashboard)
3. Change to shelter_manager (should redirect to shelter dashboard)
4. Change to officer (should redirect to officer dashboard)
5. Expected: Smooth transitions between dashboards

---

## Debug Logging Guide

### Key Logs to Monitor

**In Android Studio Logcat or Flutter DevTools**:

1. **Sign-in process**:
   ```
   SignIn: user uid=xxx, resolved role=admin, suspended=false
   SignIn: routing user to dashboard route=/adminDashboard
   ```

2. **Role loading**:
   ```
   RoleService.fetchRole: fetching fresh role for uid=xxx from Firestore
   RoleService.fetchRole: fetched role=admin for uid=xxx
   ```

3. **Real-time role changes**:
   ```
   RoleService.listenToRoleChanges: role changed for uid=xxx, new role=officer
   RoleGate: role changed for uid=xxx, new role=officer
   ```

4. **Access denied**:
   ```
   RoleGate: access denied, user role=public, allowedRoles=[admin]
   ```

5. **Suspension**:
   ```
   main: user suspended, signing out
   RoleGate: user is suspended, signing out and redirecting to login
   ```

---

## Migration Checklist

- [x] Backup Firestore data before deploying
- [x] Test in development environment first
- [x] Verify all role values are lowercase in Firestore
- [x] Ensure `isSuspended` and `accountStatus` fields are correctly set
- [x] Test with multiple user roles
- [x] Monitor logs during testing
- [x] Clear app cache before testing if on physical device
- [x] Test on both iOS and Android

---

## Important Notes

1. **Role Format**: All roles in Firestore should be lowercase (admin, officer, shelter_manager, public)

2. **User Document Required**: Each user must have a document in `/users/{uid}` with at least a `role` field

3. **No Client-side Role Writes**: Users cannot change their own role via the app. This must be done server-side only (verified by Firestore rules)

4. **Real-time Updates**: The system relies on Firestore real-time listeners. Ensure your app has proper Firestore permissions

5. **Offline Support**: Firestore offline persistence is enabled, but real-time role changes won't work offline. Users will see the cached role until connectivity is restored

6. **Performance**: The app uses intelligent caching - initial loads are fast, and real-time changes are instant

---

## Troubleshooting

### Issue: User doesn't see new role after change
**Solution**:
1. Check console logs for role change detection
2. Verify Firestore listener is active
3. Force close and reopen app
4. Check if user is suspended (suspension prevents role updates)

### Issue: User can't login after role change
**Solution**:
1. Verify user has correct role in Firestore
2. Check if `isSuspended` is false
3. Verify Firestore rules allow reading the user document
4. Check console for Firestore permission errors

### Issue: Constant redirects
**Solution**:
1. Check if RoleGate's `allowedRoles` list includes the user's actual role
2. Verify role values are lowercase
3. Check if `_autoRedirectDone` guard is working in landing screen

---

## Performance Considerations

1. **Cache Usage**: The app caches roles in memory. Use `fetchRole()` for fresh data and `fetchRoleWithCache()` for speed
2. **Listener Overhead**: Each logged-in user has 2 active listeners (user doc + role listener). These are properly cleaned up on logout
3. **Firestore Reads**: Role changes trigger Firestore reads. This is intentional for security

---

## Future Improvements

1. **Offline Role Changes**: Implement local sync when app goes online
2. **Role Change Notifications**: More granular notifications about what changed
3. **Audit Logging**: Log all role changes server-side
4. **Time-based Role Expiry**: Automatically expire admin roles after X hours
5. **Role Levels**: Implement hierarchical role system (super-admin > admin > officer)

---

## Support

For issues or questions:
1. Check the debug logs (most issues are visible in logs)
2. Review test cases above
3. Verify Firestore data structure matches expected schema
4. Check Firestore security rules are deployed correctly
