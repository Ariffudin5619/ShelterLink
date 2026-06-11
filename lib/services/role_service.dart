import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:drc/constants/app_constants.dart';

/// RoleService: Manages user role fetching, caching, and real-time updates.
/// Provides a single source of truth for user roles from Firestore.
class RoleService {
  RoleService._internal();

  static final RoleService instance = RoleService._internal();

  // In-memory cache: uid -> role. Invalidated when role changes.
  static final _cache = <String, String>{};

  // Real-time listeners: uid -> stream subscription
  static final _listeners =
      <String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>{};

  // Callbacks for role changes
  static final _roleChangeCallbacks = <String, List<Function(String)>>{};

  /// Returns the role string for the given user, or 'public' when unknown.
  /// Always fetches fresh data from Firestore (does not use cache).
  /// Use [fetchRoleWithCache] if cache is acceptable.
  static Future<String> fetchRole(User? user) async {
    if (user == null) {
      // ignore: avoid_print
      print('RoleService.fetchRole: user is null, returning public');
      return AppConstants.rolePublic;
    }
    final uid = user.uid;
    // ignore: avoid_print
    print(
      'RoleService.fetchRole: fetching fresh role for uid=$uid from Firestore',
    );
    try {
      final doc = await FirebaseFirestore.instance
          .collection(AppConstants.collectionUsers)
          .doc(uid)
          .get();
      if (doc.exists) {
        final data = doc.data();
        final role = (data?[AppConstants.fieldRole] is String)
            ? (data![AppConstants.fieldRole] as String).toLowerCase()
            : AppConstants.rolePublic;
        // ignore: avoid_print
        print('RoleService.fetchRole: fetched role=$role for uid=$uid');
        return role;
      } else {
        // ignore: avoid_print
        print(
          'RoleService.fetchRole: user doc does not exist for uid=$uid, returning public',
        );
        return AppConstants.rolePublic;
      }
    } catch (e) {
      // ignore: avoid_print
      print('RoleService.fetchRole: error fetching role for uid=$uid: $e');
      return AppConstants.rolePublic;
    }
  }

  /// Returns the cached role if available, otherwise fetches from Firestore.
  /// Cache is more efficient but may be stale. Use [fetchRole] for always-fresh data.
  static Future<String> fetchRoleWithCache(User? user) async {
    if (user == null) return AppConstants.rolePublic;
    final uid = user.uid;
    if (_cache.containsKey(uid)) {
      // ignore: avoid_print
      print(
        'RoleService.fetchRoleWithCache: returning cached role=${_cache[uid]} for uid=$uid',
      );
      return _cache[uid]!;
    }
    return fetchRole(user);
  }

  /// Invalidates the cached role for a user (e.g., after a role change).
  static void invalidateCache(String uid) {
    // ignore: avoid_print
    print('RoleService.invalidateCache: invalidating cache for uid=$uid');
    _cache.remove(uid);
  }

  /// Invalidates all cached roles.
  static void invalidateAllCache() {
    // ignore: avoid_print
    print('RoleService.invalidateAllCache: clearing entire role cache');
    _cache.clear();
  }

  /// Sets up a real-time listener for role changes on a user.
  /// When the user's role changes in Firestore, [callback] is invoked with the new role.
  /// Returns a function to cancel the listener.
  static Function() listenToRoleChanges(String uid, Function(String) callback) {
    // ignore: avoid_print
    print('RoleService.listenToRoleChanges: setting up listener for uid=$uid');
    try {
      // Cancel any existing listener for this uid
      _listeners[uid]?.cancel();

      // Set up new listener
      _listeners[uid] = FirebaseFirestore.instance
          .collection(AppConstants.collectionUsers)
          .doc(uid)
          .snapshots()
          .listen(
            (doc) {
              try {
                if (doc.exists) {
                  final data = doc.data();
                  final role = (data?[AppConstants.fieldRole] is String)
                      ? (data![AppConstants.fieldRole] as String).toLowerCase()
                      : AppConstants.rolePublic;
                  // ignore: avoid_print
                  print(
                    'RoleService.listenToRoleChanges: role changed for uid=$uid, new role=$role',
                  );
                  // Invalidate cache for this user
                  invalidateCache(uid);
                  // Update cache with new role
                  _cache[uid] = role;
                  // Notify all callbacks
                  callback(role);
                  _notifyRoleChangeCallbacks(uid, role);
                }
              } catch (e) {
                // ignore: avoid_print
                print(
                  'RoleService.listenToRoleChanges: error processing snapshot for uid=$uid: $e',
                );
              }
            },
            onError: (e) {
              // ignore: avoid_print
              print(
                'RoleService.listenToRoleChanges: listener error for uid=$uid: $e',
              );
            },
          );

      // Return cancel function
      return () => cancelRoleListener(uid);
    } catch (e) {
      // ignore: avoid_print
      print(
        'RoleService.listenToRoleChanges: failed to set up listener for uid=$uid: $e',
      );
      return () {};
    }
  }

  /// Cancels the real-time listener for a user's role.
  static void cancelRoleListener(String uid) {
    // ignore: avoid_print
    print('RoleService.cancelRoleListener: canceling listener for uid=$uid');
    _listeners[uid]?.cancel();
    _listeners.remove(uid);
  }

  /// Cancels all real-time listeners.
  static void cancelAllListeners() {
    // ignore: avoid_print
    print('RoleService.cancelAllListeners: canceling all listeners');
    for (final sub in _listeners.values) {
      sub.cancel();
    }
    _listeners.clear();
  }

  /// Registers a callback to be notified when a user's role changes.
  static void onRoleChange(String uid, Function(String) callback) {
    // ignore: avoid_print
    print('RoleService.onRoleChange: registering callback for uid=$uid');
    _roleChangeCallbacks.putIfAbsent(uid, () => []).add(callback);
  }

  /// Removes a role change callback.
  static void offRoleChange(String uid, Function(String) callback) {
    // ignore: avoid_print
    print('RoleService.offRoleChange: unregistering callback for uid=$uid');
    _roleChangeCallbacks[uid]?.remove(callback);
  }

  static void _notifyRoleChangeCallbacks(String uid, String role) {
    final callbacks = _roleChangeCallbacks[uid] ?? [];
    for (final callback in callbacks) {
      try {
        callback(role);
      } catch (e) {
        // ignore: avoid_print
        print(
          'RoleService._notifyRoleChangeCallbacks: error calling callback for uid=$uid: $e',
        );
      }
    }
  }

  /// Convenience check for shelter manager role.
  static Future<bool> isShelterManager(User? user) async {
    final r = await fetchRole(user);
    return r.toLowerCase() == AppConstants.roleShelterManager;
  }

  /// Checks if user has any management role (admin, officer, or shelter_manager).
  static Future<bool> isManagementRole(User? user) async {
    final r = await fetchRole(user);
    return AppConstants.managementRoles.contains(r.toLowerCase());
  }

  /// Checks if a user is an admin.
  static Future<bool> isAdmin(User? user) async {
    final r = await fetchRole(user);
    return r.toLowerCase() == AppConstants.roleAdmin;
  }

  /// Checks if a user is an officer.
  static Future<bool> isOfficer(User? user) async {
    final r = await fetchRole(user);
    return r.toLowerCase() == AppConstants.roleOfficer;
  }

  /// Ensures the current user is a shelter manager. If not, shows a SnackBar and returns false.
  static Future<bool> ensureShelterManager(
    BuildContext context, {
    User? user,
  }) async {
    final u = user ?? FirebaseAuth.instance.currentUser;
    final role = await fetchRole(u);
    if (role.toLowerCase() == AppConstants.roleShelterManager) return true;
    if (context.mounted) {
      AppSnackbar.showError(
        context,
        'Only shelter managers can access this feature.',
      );
    }
    return false;
  }

  /// Ensures the current user is an admin. If not, shows a SnackBar and returns false.
  static Future<bool> ensureAdmin(BuildContext context, {User? user}) async {
    final u = user ?? FirebaseAuth.instance.currentUser;
    final role = await fetchRole(u);
    if (role.toLowerCase() == AppConstants.roleAdmin) return true;
    if (context.mounted) {
      AppSnackbar.showError(context, 'Only admins can access this feature.');
    }
    return false;
  }

  /// Ensures the current user is authorized to manage the given shelter document.
  /// Authorization succeeds when the user's role is `shelter_manager` OR the user's uid matches `managerId` in the shelter doc.
  static Future<bool> ensureAuthorizedForShelter(
    BuildContext context,
    DocumentSnapshot<Map<String, dynamic>> doc, {
    User? user,
  }) async {
    final u = user ?? FirebaseAuth.instance.currentUser;
    if (u == null) {
      if (context.mounted) {
        AppSnackbar.showError(
          context,
          'You must be signed in to perform this action.',
        );
      }
      return false;
    }
    final role = await fetchRole(u);
    if (role.toLowerCase() == AppConstants.roleShelterManager) return true;
    final data = doc.data() ?? {};
    final managerId = data[AppConstants.fieldManagerId]?.toString();
    if (managerId != null && managerId == u.uid) return true;
    if (context.mounted) {
      AppSnackbar.showError(
        context,
        'Only shelter managers can access this feature.',
      );
    }
    return false;
  }

  /// Lightweight permission check without UI side-effects.
  static Future<bool> canManageShelter(
    User? user,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final u = user ?? FirebaseAuth.instance.currentUser;
    if (u == null) return false;
    final role = await fetchRole(u);
    if (role.toLowerCase() == AppConstants.roleShelterManager) return true;
    final data = doc.data() ?? {};
    final managerId = data[AppConstants.fieldManagerId]?.toString();
    if (managerId != null && managerId == u.uid) return true;
    return false;
  }

  /// Disposes all listeners and clears cache.
  static void dispose() {
    // ignore: avoid_print
    print('RoleService.dispose: disposing all listeners and clearing cache');
    cancelAllListeners();
    invalidateAllCache();
    _roleChangeCallbacks.clear();
  }
}
