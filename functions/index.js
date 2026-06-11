const functions = require("firebase-functions");
const admin = require("firebase-admin");

admin.initializeApp();

exports.alertOnCloseObject = functions.database
  .ref('/devices/{deviceId}/distance')
  .onWrite(async (change, context) => {
    const before = change.before.exists() ? change.before.val() : null;
    const after = change.after.exists() ? change.after.val() : null;

    const beforeVal = typeof before === 'number' ? before : parseFloat(before || '0');
    const afterVal = typeof after === 'number' ? after : parseFloat(after || '0');

    const threshold = 20; // keep existing threshold logic
    const deviceId = context.params.deviceId || 'unknown-device';

    // only send when crossing below threshold (object got too close / flooded)
    if (afterVal < threshold && (before === null || beforeVal >= threshold)) {
      // Fetch friendly location (do not show deviceId in notification)
      let location = 'unknown location';
      try {
        const locSnap = await admin.database().ref(`/devices/${deviceId}/location`).once('value');
        const loc = locSnap.val();
        if (loc) location = loc;
      } catch (locErr) {
        console.error('Failed to read device location:', locErr);
      }

      // Use the triggered distance (afterVal) and round to 1 decimal place
      let distance = null;
      if (Number.isFinite(afterVal)) {
        distance = Math.round(afterVal * 10) / 10;
      }

      const distanceText = distance !== null ? `${distance.toFixed(1)} cm` : 'unavailable';
      const body = `Water level at ${location} is at danger level. Distance between the water surface and sensor is ${distanceText}.`;

      try {
        await admin.messaging().send({
          topic: 'flood_alerts',
          notification: {
            title: '🚨 Flood Alert',
            body: body,
          },
          data: {
            // minimal, non-technical fields for client-side handling
            location: location,
            distance: distance !== null ? String(distance) : '',
            status: 'danger',
          },
        });

        console.log(`Flood alert notification sent successfully for ${location}`);
      } catch (err) {
        console.error('Failed to send flood alert notification:', err);
      }
    }

    return null;
  });

// Callable function to create a new user (Auth + Firestore) securely.
// Only callable by authenticated users whose `/users/{uid}.role` is 'admin'.
exports.createUser = functions.https.onCall(async (data, context) => {
  // Basic auth check
  if (!context.auth || !context.auth.uid) {
    throw new functions.https.HttpsError('unauthenticated', 'Request had no authenticated user.');
  }

  const callerUid = context.auth.uid;

  // Retrieve caller's role from Firestore
  try {
    const callerDoc = await admin.firestore().collection('users').doc(callerUid).get();
    const callerRole = callerDoc.exists && callerDoc.data() && callerDoc.data().role ? String(callerDoc.data().role).toLowerCase() : null;
    if (callerRole !== 'admin') {
      throw new functions.https.HttpsError('permission-denied', 'Only admins can create users.');
    }
  } catch (err) {
    if (err instanceof functions.https.HttpsError) throw err;
    console.error('createUser: failed to verify caller role', err);
    throw new functions.https.HttpsError('internal', 'Failed to verify caller permissions.');
  }

  // Validate input
  const email = data && data.email ? String(data.email).trim().toLowerCase() : null;
  const password = data && data.password ? String(data.password) : null;
  const fullName = data && data.fullName ? String(data.fullName) : null;
  const role = data && data.role ? String(data.role).toLowerCase() : 'public';

  if (!email || !password || password.length < 8 || !fullName) {
    throw new functions.https.HttpsError('invalid-argument', 'Missing or invalid parameters.');
  }

  try {
    // Ensure no existing user with the same email in Auth
    let existingUser = null;
    try {
      existingUser = await admin.auth().getUserByEmail(email);
    } catch (e) {
      // If error.code == 'auth/user-not-found' then proceed
      existingUser = null;
    }
    if (existingUser) {
      throw new functions.https.HttpsError('already-exists', 'An account with that email already exists.');
    }

    // Create the auth user
    const userRecord = await admin.auth().createUser({
      email: email,
      password: password,
      displayName: fullName,
      emailVerified: false,
      disabled: false,
    });

    const uid = userRecord.uid;

    // Create Firestore user document with required profile fields
    const now = admin.firestore.FieldValue.serverTimestamp();
    const userDoc = {
      accountStatus: 'active',
      bio: '',
      createdAt: now,
      email: email,
      emailVerified: false,
      fullName: fullName,
      isSuspended: false,
      name: data && data.displayName ? String(data.displayName) : fullName,
      phone: data && data.phoneNumber ? String(data.phoneNumber) : '',
      phoneNumber: data && data.phoneNumber ? String(data.phoneNumber) : '',
      photoUrl: data && data.photoUrl ? String(data.photoUrl) : '',
      role: role,
      suspendedAt: null,
      suspendedBy: null,
      suspensionReason: null,
      updatedAt: now,
    };

    await admin.firestore().collection('users').doc(uid).set(userDoc);

    // Attempt to generate an email verification link so the admin can send it to the user.
    // Note: actually sending an email requires an email provider (SendGrid, etc.).
    let verificationLink = null;
    try {
      const actionCodeSettings = data && data.continueUrl ? { url: String(data.continueUrl), handleCodeInApp: true } : { handleCodeInApp: true };
      verificationLink = await admin.auth().generateEmailVerificationLink(email, actionCodeSettings);
    } catch (linkErr) {
      console.error('createUser: failed to generate verification link', linkErr);
      verificationLink = null;
    }

    // Optionally: set custom claims (not required for current rules but might be useful)
    // await admin.auth().setCustomUserClaims(uid, { role: role });

    return { uid: uid, email: email, role: role, verificationLink: verificationLink };
  } catch (err) {
    console.error('createUser: error creating user', err);
    if (err instanceof functions.https.HttpsError) throw err;
    throw new functions.https.HttpsError('internal', 'Failed to create user.');
  }
});