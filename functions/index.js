const {
  createHash,
  createHmac,
  randomBytes,
  timingSafeEqual,
} = require("crypto");
const {setGlobalOptions} = require("firebase-functions");
const {
  onCall,
  onRequest,
  HttpsError,
} = require("firebase-functions/v2/https");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const {initializeApp} = require("firebase-admin/app");
const {
  getFirestore,
  FieldValue,
  Timestamp,
} = require("firebase-admin/firestore");
const {getAuth} = require("firebase-admin/auth");
const OpenAI = require("openai");

initializeApp();
setGlobalOptions({maxInstances: 10});

exports.verifyAdminAccess = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const userId = request.auth.uid;
  const userDoc = await getFirestore()
      .collection("users")
      .doc(userId)
      .get();

  if (!userDoc.exists || userDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  return {authorized: true};
});

exports.createStudent = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  const userDoc = await db
      .collection("users")
      .doc(request.auth.uid)
      .get();

  if (!userDoc.exists || userDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  const {name, school, grade, studentNumber, gender} =
    request.data || {};

  if (
    typeof name !== "string" || !name.trim() ||
    typeof school !== "string" || !school.trim() ||
    typeof grade !== "string" || !grade.trim() ||
    typeof studentNumber !== "string" ||
    !studentNumber.trim() ||
    !["male", "female"].includes(gender)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Valid student details are required.",
    );
  }

  const normalizedNumber = studentNumber.trim();
  const normalizedSchool = school.trim();

  const reservationId = Buffer.from(
      JSON.stringify([normalizedSchool, normalizedNumber]),
  ).toString("base64url");

  const reservationRef = db
      .collection("studentNumberReservations")
      .doc(reservationId);

  const studentRef = db.collection("students").doc();

  const student = {
    name: name.trim(),
    school: normalizedSchool,
    grade: grade.trim(),
    studentNumber: normalizedNumber,
    gender,
    busId: "",
  };

  await db.runTransaction(async (transaction) => {
    const reservation = await transaction.get(reservationRef);

    if (reservation.exists) {
      throw new HttpsError(
          "already-exists",
          "This student number already exists in this school.",
      );
    }

    const existingStudents = await transaction.get(
        db.collection("students")
            .where("school", "==", normalizedSchool)
            .where("studentNumber", "==", normalizedNumber)
            .limit(1),
    );

    if (!existingStudents.empty) {
      throw new HttpsError(
          "already-exists",
          "This student number already exists in this school.",
      );
    }

    transaction.create(reservationRef, {
      school: normalizedSchool,
      studentNumber: normalizedNumber,
      studentId: studentRef.id,
    });

    transaction.create(studentRef, student);
  });

  return {
    success: true,
    studentId: studentRef.id,
  };
});

/**
 * Normalises a Saudi mobile number to +9665XXXXXXXX.
 * Accepts 05XXXXXXXX, 5XXXXXXXX, 9665XXXXXXXX or +9665XXXXXXXX
 * (spaces and dashes are ignored).
 *
 * @param {*} value Raw value.
 * @return {string|null} Normalised number, or null when invalid.
 */
function normalizeSaudiPhone(value) {
  if (typeof value !== "string") return null;

  const digits = value.replace(/[\s-]/g, "");
  const match = /^(?:\+?966|0)?(5\d{8})$/.exec(digits);

  return match ? `+966${match[1]}` : null;
}

/**
 * Rejects a phone number already used by another account.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} phone Normalised phone number.
 * @param {string|null} ownUid UID allowed to keep the number, if any.
 * @return {Promise<void>}
 */
async function assertPhoneNotUsed(db, phone, ownUid) {
  const existing = await db.collection("users")
      .where("phone", "==", phone)
      .limit(2)
      .get();

  if (existing.docs.some((doc) => doc.id !== ownUid)) {
    throw new HttpsError(
        "already-exists",
        "This mobile number is already used by another account.",
    );
  }
}

exports.createParent = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  const adminDoc = await db
      .collection("users")
      .doc(request.auth.uid)
      .get();

  if (!adminDoc.exists || adminDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  const {name, email, phone, studentIds} = request.data || {};
  const normalizedPhone = normalizeSaudiPhone(phone);
  const normalizedName =
    typeof name === "string" ? name.trim() : "";
  const normalizedEmail =
    typeof email === "string" ? email.trim().toLowerCase() : "";

  if (
    !normalizedName ||
    normalizedName.length > 150 ||
    !normalizedPhone ||
    normalizedEmail.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail) ||
    !Array.isArray(studentIds) ||
    studentIds.length === 0 ||
    studentIds.length > 100 ||
    studentIds.some(
        (id) => typeof id !== "string" || !id.trim(),
    )
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Enter a valid name, email, Saudi mobile number, and 1 to 100 " +
        "students.",
    );
  }

  const uniqueStudentIds = [...new Set(
      studentIds.map((id) => id.trim()),
  )];

  const studentRefs = uniqueStudentIds.map(
      (id) => db.collection("students").doc(id),
  );

  const studentDocs = await db.getAll(...studentRefs);

  await assertPhoneNotUsed(db, normalizedPhone, null);

  if (studentDocs.some((doc) => !doc.exists)) {
    throw new HttpsError(
        "not-found",
        "One or more selected students could not be found.",
    );
  }

  let parentUser;

  try {
    parentUser = await getAuth().createUser({
      email: normalizedEmail,
      displayName: normalizedName,
      emailVerified: false,
      password: randomBytes(32).toString("hex"),
    });
  } catch (error) {
    if (error.code === "auth/email-already-exists") {
      throw new HttpsError(
          "already-exists",
          "An account with this email already exists.",
      );
    }

    console.error("Parent Authentication creation failed:", error);
    throw new HttpsError(
        "internal",
        "Could not create the parent account.",
    );
  }

  try {
    await db.collection("users").doc(parentUser.uid).create({
      name: normalizedName,
      email: normalizedEmail,
      phone: normalizedPhone,
      role: "parent",
      studentIds: uniqueStudentIds,
      studentId: uniqueStudentIds[0],
      isDemo: false,
    });
  } catch (error) {
    try {
      await getAuth().deleteUser(parentUser.uid);
    } catch (cleanupError) {
      console.error(
          "Could not clean up parent Auth account:",
          cleanupError,
      );
    }

    console.error("Parent profile creation failed:", error);
    throw new HttpsError(
        "internal",
        "Could not save the parent profile. Please check before retrying.",
    );
  }

  return {
    success: true,
    parentId: parentUser.uid,
    email: normalizedEmail,
  };
});

exports.createDriver = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  const adminDoc = await db
      .collection("users")
      .doc(request.auth.uid)
      .get();

  if (!adminDoc.exists || adminDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  const {name, email, phone} = request.data || {};
  const normalizedName =
    typeof name === "string" ? name.trim() : "";
  const normalizedEmail =
    typeof email === "string" ? email.trim().toLowerCase() : "";
  const normalizedPhone = normalizeSaudiPhone(phone);

  if (
    !normalizedName ||
    normalizedName.length > 150 ||
    normalizedEmail.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail) ||
    !normalizedPhone
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Enter a valid name, email, and Saudi mobile number.",
    );
  }

  await assertPhoneNotUsed(db, normalizedPhone, null);

  let driverUser;

  try {
    driverUser = await getAuth().createUser({
      email: normalizedEmail,
      displayName: normalizedName,
      emailVerified: false,
      password: randomBytes(32).toString("hex"),
    });
  } catch (error) {
    if (error.code === "auth/email-already-exists") {
      throw new HttpsError(
          "already-exists",
          "An account with this email already exists.",
      );
    }

    console.error("Driver Authentication creation failed:", error);
    throw new HttpsError(
        "internal",
        "Could not create the driver account.",
    );
  }

  try {
    await db.collection("users").doc(driverUser.uid).create({
      name: normalizedName,
      email: normalizedEmail,
      phone: normalizedPhone,
      role: "driver",
      isDemo: false,
      phoneIsDemo: false,
    });
  } catch (error) {
    try {
      await getAuth().deleteUser(driverUser.uid);
    } catch (cleanupError) {
      console.error(
          "Could not clean up driver Auth account:",
          cleanupError,
      );
    }

    console.error("Driver profile creation failed:", error);
    throw new HttpsError(
        "internal",
        "Could not save the driver profile. Please check before retrying.",
    );
  }

  await db.collection("audit_logs").add({
    entity: "driver",
    action: "driver_created",
    actorUid: request.auth.uid,
    driverId: driverUser.uid,
    createdAt: FieldValue.serverTimestamp(),
  }).catch((error) => logger.warn("Driver audit log failed", error));

  return {
    success: true,
    driverId: driverUser.uid,
    email: normalizedEmail,
  };
});

exports.updateDriver = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();

  const adminDoc = await db
      .collection("users")
      .doc(request.auth.uid)
      .get();

  if (!adminDoc.exists || adminDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  const {driverId, name, phone} = request.data || {};

  const normalizedId =
    typeof driverId === "string" ? driverId.trim() : "";
  const normalizedName =
    typeof name === "string" ? name.trim() : "";
  const normalizedPhone = normalizeSaudiPhone(phone);

  if (
    !normalizedId ||
    normalizedId.includes("/") ||
    !normalizedName ||
    normalizedName.length > 150 ||
    !normalizedPhone
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Enter a valid name and Saudi mobile number.",
    );
  }

  const driverRef = db.collection("users").doc(normalizedId);
  const driverDoc = await driverRef.get();

  if (!driverDoc.exists || driverDoc.data().role !== "driver") {
    throw new HttpsError(
        "not-found",
        "Driver account was not found.",
    );
  }

  const driver = driverDoc.data();

  // Optional: omitted or unchanged keeps the current sign-in email.
  const oldEmail = typeof driver.email === "string" ?
    driver.email.trim().toLowerCase() : "";
  const rawEmail = (request.data || {}).email;
  const email = typeof rawEmail === "string" && rawEmail.trim() ?
    rawEmail.trim().toLowerCase() : oldEmail;
  const emailChanged = email !== oldEmail;

  if (emailChanged && (email.length > 254 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))) {
    throw new HttpsError("invalid-argument", "Enter a valid email.");
  }

  await assertPhoneNotUsed(db, normalizedPhone, normalizedId);

  // Change the sign-in email in Firebase Auth first, so the profile never
  // shows an email the driver cannot sign in with.
  if (emailChanged) {
    try {
      await getAuth().updateUser(normalizedId, {email});
    } catch (error) {
      if (error.code === "auth/email-already-exists") {
        throw new HttpsError(
            "already-exists",
            "An account with this email already exists.",
        );
      }
      if (error.code === "auth/invalid-email") {
        throw new HttpsError("invalid-argument", "Enter a valid email.");
      }
      throw error;
    }
  }

  const now = FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.update(driverRef, {
    name: normalizedName,
    phone: normalizedPhone,
    ...(emailChanged ? {email} : {}),
    updatedAt: now,
  });
  batch.create(db.collection("audit_logs").doc(), {
    entity: "driver",
    action: "driver_updated",
    actorUid: request.auth.uid,
    driverId: normalizedId,
    nameChanged: normalizedName !== driver.name,
    phoneChanged: normalizedPhone !== driver.phone,
    emailChanged,
    createdAt: now,
  });

  try {
    await batch.commit();
  } catch (error) {
    if (emailChanged && oldEmail) {
      // Roll the Auth email back so Auth and the profile stay in step.
      await getAuth().updateUser(normalizedId, {email: oldEmail})
          .catch((rollback) =>
            logger.error("Driver email rollback failed", rollback));
    }
    throw error;
  }

  try {
    await getAuth().updateUser(normalizedId, {displayName: normalizedName});
  } catch (error) {
    // The profile is the source of truth; the Auth display name is cosmetic.
    logger.warn("Driver Auth display name update failed", error);
  }

  return {
    success: true,
    driverId: normalizedId,
  };
});

exports.deleteDriver = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  const adminDoc = await db
      .collection("users")
      .doc(request.auth.uid)
      .get();

  if (!adminDoc.exists || adminDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  const driverId = request.data && request.data.driverId;

  if (
    typeof driverId !== "string" ||
    !driverId.trim() ||
    driverId === request.auth.uid
  ) {
    throw new HttpsError(
        "invalid-argument",
        "A valid driver ID is required.",
    );
  }

  const driverRef = db.collection("users").doc(driverId);
  const driverDoc = await driverRef.get();

  if (!driverDoc.exists || driverDoc.data().role !== "driver") {
    throw new HttpsError(
        "not-found",
        "The driver account could not be found.",
    );
  }

  const assignedBuses = await db
      .collection("buses")
      .where("driverId", "==", driverId)
      .limit(1)
      .get();

  if (!assignedBuses.empty) {
    throw new HttpsError(
        "failed-precondition",
        "Reassign this driver's bus before deleting the account.",
    );
  }

  const driverData = driverDoc.data();

  // Remove the profile first to prevent normal role-based access.
  await driverRef.delete();

  try {
    await getAuth().deleteUser(driverId);
  } catch (error) {
    if (error.code === "auth/user-not-found") {
      return {success: true, driverId};
    }

    console.error("Driver Authentication deletion failed:", error);

    try {
      // Restore the profile if Authentication deletion fails.
      await driverRef.set(driverData);
    } catch (restoreError) {
      console.error("Driver profile restoration failed:", restoreError);
      throw new HttpsError(
          "internal",
          "Deletion failed and profile restoration needs review.",
      );
    }

    throw new HttpsError(
        "internal",
        "Could not delete the driver's Authentication account.",
    );
  }

  return {
    success: true,
    driverId,
  };
});

exports.createBus = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  const {
    busNumber,
    school,
    route,
    driverId,
    gender,
  } = request.data || {};

  const normalizedBusNumber =
    typeof busNumber === "string" ? busNumber.trim() : "";
  const normalizedSchool =
    typeof school === "string" ? school.trim() : "";
  const normalizedRoute =
    typeof route === "string" ? route.trim() : "";
  const normalizedDriverId =
    typeof driverId === "string" ? driverId.trim() : "";

  if (
    !normalizedBusNumber ||
    normalizedBusNumber.length > 50 ||
    !normalizedSchool ||
    normalizedSchool.length > 150 ||
    !normalizedRoute ||
    normalizedRoute.length > 200 ||
    !["male", "female"].includes(gender)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Valid bus details are required.",
    );
  }

  const normalizedNumberKey = normalizedBusNumber.toLowerCase();

  const busReservationRef = getBusNumberReservationRef(
      db,
      normalizedBusNumber,
  );

  const driverReservationRef = getDriverReservationRef(
      db,
      normalizedDriverId,
  );

  const busRef = db.collection("buses").doc();

  return db.runTransaction(async (transaction) => {
    // Read all existing buses to check legacy records.
    const existingBuses = await transaction.get(
        db.collection("buses"),
    );

    const busReservation = await transaction.get(busReservationRef);

    const duplicateBus = existingBuses.docs.some((doc) => {
      const existingNumber = doc.data().busNumber;

      return typeof existingNumber === "string" &&
        existingNumber.trim().toLowerCase() === normalizedNumberKey;
    });

    if (duplicateBus || busReservation.exists) {
      throw new HttpsError(
          "already-exists",
          "A bus with this number already exists.",
      );
    }

    let driverDoc = null;
    let driverReservation = null;

    if (normalizedDriverId) {
      const driverRef = db.collection("users").doc(normalizedDriverId);

      driverDoc = await transaction.get(driverRef);
      driverReservation = await transaction.get(driverReservationRef);

      if (!driverDoc.exists || driverDoc.data().role !== "driver") {
        throw new HttpsError(
            "not-found",
            "The selected driver could not be found.",
        );
      }

      const driverAlreadyAssigned = existingBuses.docs.some((doc) => {
        return doc.data().driverId === normalizedDriverId;
      });

      if (driverAlreadyAssigned || driverReservation.exists) {
        throw new HttpsError(
            "failed-precondition",
            "The selected driver is already assigned to a bus.",
        );
      }
    }

    // Reserve the number and driver atomically with bus creation.
    transaction.create(busReservationRef, {
      busId: busRef.id,
      busNumber: normalizedBusNumber,
      createdAt: new Date(),
    });

    if (driverReservationRef) {
      transaction.create(driverReservationRef, {
        busId: busRef.id,
        driverId: normalizedDriverId,
        createdAt: new Date(),
      });
    }

    transaction.create(busRef, {
      busNumber: normalizedBusNumber,
      school: normalizedSchool,
      route: normalizedRoute,
      driverId: normalizedDriverId,
      gender,
      isDemo: false,
    });

    return {
      success: true,
      busId: busRef.id,
    };
  });
});

exports.updateBus = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  const {
    busId,
    busNumber,
    school,
    route,
    driverId,
    gender,
  } = request.data || {};

  const normalizedBusId =
    typeof busId === "string" ? busId.trim() : "";
  const normalizedBusNumber =
    typeof busNumber === "string" ? busNumber.trim() : "";
  const normalizedSchool =
    typeof school === "string" ? school.trim() : "";
  const normalizedRoute =
    typeof route === "string" ? route.trim() : "";
  const normalizedDriverId =
    typeof driverId === "string" ? driverId.trim() : "";

  if (
    !normalizedBusId ||
    !normalizedBusNumber ||
    normalizedBusNumber.length > 50 ||
    !normalizedSchool ||
    normalizedSchool.length > 150 ||
    !normalizedRoute ||
    normalizedRoute.length > 200 ||
    !["male", "female"].includes(gender)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Valid bus details are required.",
    );
  }

  const busRef = db.collection("buses").doc(normalizedBusId);
  const newNumberKey = normalizedBusNumber.toLowerCase();
  const newNumberReservationRef = getBusNumberReservationRef(
      db,
      normalizedBusNumber,
  );
  const newDriverReservationRef = getDriverReservationRef(
      db,
      normalizedDriverId,
  );

  return db.runTransaction(async (transaction) => {
    // Read the existing buses to check legacy records and assignments.
    const existingBuses = await transaction.get(
        db.collection("buses"),
    );

    const currentBusDoc = existingBuses.docs.find(
        (doc) => doc.id === normalizedBusId,
    );

    if (!currentBusDoc) {
      throw new HttpsError(
          "not-found",
          "The bus could not be found.",
      );
    }

    const currentBus = currentBusDoc.data();

    // Keep assigned students consistent with the bus school and gender.
    const schoolOrGenderChanged =
      currentBus.school !== normalizedSchool ||
      currentBus.gender !== gender;

    if (schoolOrGenderChanged) {
      const assignedStudents = await transaction.get(
          db.collection("students").where("busId", "==", normalizedBusId),
      );

      if (!assignedStudents.empty) {
        throw new HttpsError(
            "failed-precondition",
            "The bus school or gender cannot be changed while " +
            "students are assigned.",
        );
      }
    }

    const oldBusNumber = currentBus.busNumber;
    const oldDriverId = typeof currentBus.driverId === "string" ?
      currentBus.driverId.trim() : "";

    if (
      typeof oldBusNumber !== "string" ||
      !oldBusNumber.trim()
    ) {
      throw new HttpsError(
          "failed-precondition",
          "The existing bus number must be reviewed before editing.",
      );
    }


    const oldNumberReservationRef = getBusNumberReservationRef(
        db,
        oldBusNumber,
    );
    const oldDriverReservationRef = getDriverReservationRef(
        db,
        oldDriverId,
    );

    // Read all reservation documents before making any writes.
    const newNumberReservation = await transaction.get(
        newNumberReservationRef,
    );
    const oldNumberReservation =
      oldNumberReservationRef.path === newNumberReservationRef.path ?
        newNumberReservation :
        await transaction.get(oldNumberReservationRef);

    let newDriverDoc = null;
    let newDriverReservation = null;
    let oldDriverReservation = null;

    if (normalizedDriverId) {
      newDriverDoc = await transaction.get(
          db.collection("users").doc(normalizedDriverId),
      );
      newDriverReservation = await transaction.get(
          newDriverReservationRef,
      );
    }

    if (oldDriverReservationRef) {
      if (
        newDriverReservationRef &&
        oldDriverReservationRef.path === newDriverReservationRef.path
      ) {
        oldDriverReservation = newDriverReservation;
      } else {
        oldDriverReservation = await transaction.get(
            oldDriverReservationRef,
        );
      }
    }

    // Reject duplicate bus numbers, excluding this bus itself.
    const duplicateBus = existingBuses.docs.some((doc) => {
      if (doc.id === normalizedBusId) return false;

      const existingNumber = doc.data().busNumber;
      return typeof existingNumber === "string" &&
        existingNumber.trim().toLowerCase() === newNumberKey;
    });

    if (
      duplicateBus ||
      (newNumberReservation.exists &&
        newNumberReservation.data().busId !== normalizedBusId)
    ) {
      throw new HttpsError(
          "already-exists",
          "A bus with this number already exists.",
      );
    }


    if (normalizedDriverId) {
      if (
        !newDriverDoc.exists ||
         newDriverDoc.data().role !== "driver"
      ) {
        throw new HttpsError(
            "not-found",
            "The selected driver could not be found.",
        );
      }

      const driverAlreadyAssigned = existingBuses.docs.some((doc) => {
        return doc.id !== normalizedBusId &&
          doc.data().driverId === normalizedDriverId;
      });

      if (
        driverAlreadyAssigned ||
        (newDriverReservation.exists &&
          newDriverReservation.data().busId !== normalizedBusId)
      ) {
        throw new HttpsError(
            "failed-precondition",
            "The selected driver is already assigned to a bus.",
        );
      }
    }

    // Delete the old number reservation only when the number changed
    // and the reservation belongs to this bus.
    if (
      oldNumberReservationRef.path !== newNumberReservationRef.path &&
      oldNumberReservation.exists &&
      oldNumberReservation.data().busId === normalizedBusId
    ) {
      transaction.delete(oldNumberReservationRef);
    }

    // Delete the old driver reservation only when the driver changed
    // and the reservation belongs to this bus.
    const driverChanged = oldDriverId !== normalizedDriverId;
    if (
      driverChanged &&
      oldDriverReservationRef &&
      oldDriverReservation &&
      oldDriverReservation.exists &&
      oldDriverReservation.data().busId === normalizedBusId
    ) {
      transaction.delete(oldDriverReservationRef);
    }

    // Create reservations when missing, including for legacy buses.
    if (!newNumberReservation.exists) {
      transaction.create(newNumberReservationRef, {
        busId: normalizedBusId,
        busNumber: normalizedBusNumber,
        createdAt: new Date(),
      });
    }

    if (
      normalizedDriverId &&
      !newDriverReservation.exists
    ) {
      transaction.create(newDriverReservationRef, {
        busId: normalizedBusId,
        driverId: normalizedDriverId,
        createdAt: new Date(),
      });
    }

    transaction.update(busRef, {
      busNumber: normalizedBusNumber,
      school: normalizedSchool,
      route: normalizedRoute,
      driverId: normalizedDriverId,
      gender,
    });

    return {
      success: true,
      busId: normalizedBusId,
    };
  });
});

exports.deleteBus = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  throw new HttpsError(
      "failed-precondition",
      "Bus deletion is temporarily disabled until persistent trip",
      "tracking is implemented and verified.",
  );
});


/**
 * Assigns one or more students to a bus.
 * Students must belong to the same school and gender as the bus.
 */
exports.assignStudentsToBus = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  const {busId, studentIds} = request.data || {};
  const normalizedBusId =
    typeof busId === "string" ? busId.trim() : "";

  if (
    !normalizedBusId ||
    !Array.isArray(studentIds) ||
    studentIds.length === 0 ||
    studentIds.length > 100 ||
    studentIds.some((id) => typeof id !== "string" || !id.trim())
  ) {
    throw new HttpsError(
        "invalid-argument",
        "A valid bus ID and 1 to 100 student IDs are required.",
    );
  }

  const uniqueStudentIds = [...new Set(
      studentIds.map((id) => id.trim()),
  )];

  const busRef = db.collection("buses").doc(normalizedBusId);
  const studentRefs = uniqueStudentIds.map(
      (id) => db.collection("students").doc(id),
  );

  await db.runTransaction(async (transaction) => {
    const busDoc = await transaction.get(busRef);

    if (!busDoc.exists) {
      throw new HttpsError("not-found", "The selected bus was not found.");
    }

    const bus = busDoc.data();
    const busSchool =
      typeof bus.school === "string" ? bus.school.trim() : "";

    if (!busSchool || !["male", "female"].includes(bus.gender)) {
      throw new HttpsError(
          "failed-precondition",
          "The bus school or gender information is incomplete.",
      );
    }

    // Read every student before performing any transaction writes.
    const studentDocs = [];
    for (const studentRef of studentRefs) {
      studentDocs.push(await transaction.get(studentRef));
    }

    for (let index = 0; index < studentDocs.length; index++) {
      const studentDoc = studentDocs[index];

      if (!studentDoc.exists) {
        throw new HttpsError(
            "not-found",
            `Student ${uniqueStudentIds[index]} was not found.`,
        );
      }

      const student = studentDoc.data();
      const studentSchool =
        typeof student.school === "string" ? student.school.trim() : "";
      const currentBusId =
        typeof student.busId === "string" ? student.busId.trim() : "";

      if (studentSchool !== busSchool || student.gender !== bus.gender) {
        throw new HttpsError(
            "failed-precondition",
            `Student ${uniqueStudentIds[index]} does not match the ` +
             "bus school and gender.",
        );
      }

      if (currentBusId && currentBusId !== normalizedBusId) {
        throw new HttpsError(
            "failed-precondition",
            `Student ${uniqueStudentIds[index]} is already assigned ` +
            "to another bus.",
        );
      }
    }

    for (const studentRef of studentRefs) {
      transaction.update(studentRef, {busId: normalizedBusId});
    }
  });

  return {
    success: true,
    busId: normalizedBusId,
    assignedCount: uniqueStudentIds.length,
  };
});

/**
 * Removes a student's assignment from the specified bus.
 */
exports.unassignStudentFromBus = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  const {busId, studentId} = request.data || {};
  const normalizedBusId =
    typeof busId === "string" ? busId.trim() : "";
  const normalizedStudentId =
    typeof studentId === "string" ? studentId.trim() : "";

  if (!normalizedBusId || !normalizedStudentId) {
    throw new HttpsError(
        "invalid-argument",
        "A valid bus ID and student ID are required.",
    );
  }

  const busRef = db.collection("buses").doc(normalizedBusId);
  const studentRef = db.collection("students").doc(normalizedStudentId);

  await db.runTransaction(async (transaction) => {
    const busDoc = await transaction.get(busRef);
    const studentDoc = await transaction.get(studentRef);

    if (!busDoc.exists) {
      throw new HttpsError("not-found", "The selected bus was not found.");
    }

    if (!studentDoc.exists) {
      throw new HttpsError("not-found", "The selected student was not found.");
    }

    const studentBusId =
      typeof studentDoc.data().busId === "string" ?
        studentDoc.data().busId.trim() : "";

    if (studentBusId !== normalizedBusId) {
      throw new HttpsError(
          "failed-precondition",
          "The student is not assigned to this bus.",
      );
    }

    transaction.update(studentRef, {busId: ""});
  });

  return {
    success: true,
    busId: normalizedBusId,
    studentId: normalizedStudentId,
  };
});

/**
 * Verifies that the given user has administrator access.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} uid User ID to verify.
 * @return {Promise<void>} Resolves when access is verified.
 */
async function verifyBusAdmin(db, uid) {
  const adminDoc = await db.collection("users").doc(uid).get();

  if (!adminDoc.exists || adminDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }
}

/**
 * Returns the reservation document reference for a bus number.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} busNumber Bus number to normalize.
 * @return {FirebaseFirestore.DocumentReference} Reservation reference.
 */
function getBusNumberReservationRef(db, busNumber) {
  const key = Buffer
      .from(busNumber.trim().toLowerCase(), "utf8")
      .toString("hex");

  return db.collection("busNumberReservations").doc(key);
}

/**
 * Returns the reservation document reference for a driver.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} driverId Driver user ID.
 * @return {FirebaseFirestore.DocumentReference|null} Reservation reference.
 */
function getDriverReservationRef(db, driverId) {
  if (!driverId) return null;

  return db.collection("driverBusReservations").doc(driverId);
}

// ---------------------------------------------------------------------------
// Trips (Admin). Extends the existing seer-parent trip model without
// changing it: busId, driverUid, day, direction, status, onboardCount,
// isDemo, and buses.activeTripId keep their current meaning.
// ---------------------------------------------------------------------------

const TRIP_DIRECTIONS = ["to_school", "to_home"];
const MAX_TRIP_DAYS_AHEAD = 30;

const riyadhDayFormatter = new Intl.DateTimeFormat("en-CA", {
  timeZone: "Asia/Riyadh",
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
});

/**
 * Returns the calendar day in Riyadh as YYYY-MM-DD.
 * Same format as the seer-parent riyadhDay helper.
 *
 * @param {Date} date Trusted server date.
 * @return {string} Day string.
 */
function riyadhDay(date) {
  const parts = {};
  for (const part of riyadhDayFormatter.formatToParts(date)) {
    parts[part.type] = part.value;
  }
  return `${parts.year}-${parts.month}-${parts.day}`;
}

/**
 * Checks that a value is a real calendar day in YYYY-MM-DD format.
 *
 * @param {*} value Value to check.
 * @return {boolean} True when valid.
 */
function isValidDay(value) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const parsed = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(parsed.getTime()) &&
    parsed.toISOString().slice(0, 10) === value;
}

/**
 * Returns the number of whole days from fromDay to toDay.
 *
 * @param {string} fromDay Start day (YYYY-MM-DD).
 * @param {string} toDay End day (YYYY-MM-DD).
 * @return {number} Day difference.
 */
function daysBetween(fromDay, toDay) {
  const from = Date.parse(`${fromDay}T00:00:00Z`);
  const to = Date.parse(`${toDay}T00:00:00Z`);
  return Math.round((to - from) / 86400000);
}

/**
 * Returns the reservation that prevents two trips for the same bus,
 * day, and direction.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} busId Bus document ID.
 * @param {string} day Trip day.
 * @param {string} direction Trip direction.
 * @return {FirebaseFirestore.DocumentReference} Reservation reference.
 */
function getTripSlotReservationRef(db, busId, day, direction) {
  const key = createHash("sha256")
      .update(JSON.stringify([busId, day, direction]))
      .digest("hex");

  return db.collection("tripSlotReservations").doc(key);
}

/**
 * Admin creates a scheduled trip (status "not_started").
 * Driver and school are always taken from the bus, so the trip stays
 * consistent with seerParentGetTransport (trip.driverUid == bus.driverId).
 * It does not set buses.activeTripId; only starting a trip does that.
 */
exports.createTrip = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  const {busId, day, direction, scheduledTime} = request.data || {};

  const normalizedBusId =
    typeof busId === "string" ? busId.trim() : "";
  const normalizedDay =
    typeof day === "string" ? day.trim() : "";
  const normalizedTime =
    typeof scheduledTime === "string" ? scheduledTime.trim() : "";

  if (
    !normalizedBusId ||
    normalizedBusId.length > 200 ||
    normalizedBusId.includes("/") ||
    !isValidDay(normalizedDay) ||
    !TRIP_DIRECTIONS.includes(direction) ||
    !/^([01]\d|2[0-3]):[0-5]\d$/.test(normalizedTime)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Valid bus, day, direction, and time are required.",
    );
  }

  const today = riyadhDay(new Date());
  const daysAhead = daysBetween(today, normalizedDay);

  if (daysAhead < 0 || daysAhead > MAX_TRIP_DAYS_AHEAD) {
    throw new HttpsError(
        "invalid-argument",
        "The trip day must be today or within the next 30 days.",
    );
  }

  const busRef = db.collection("buses").doc(normalizedBusId);
  const reservationRef = getTripSlotReservationRef(
      db,
      normalizedBusId,
      normalizedDay,
      direction,
  );
  const tripRef = db.collection("trips").doc();

  return db.runTransaction(async (transaction) => {
    // Read everything before any write.
    const busDoc = await transaction.get(busRef);

    if (!busDoc.exists) {
      throw new HttpsError("not-found", "The selected bus was not found.");
    }

    const bus = busDoc.data();
    const busSchool =
      typeof bus.school === "string" ? bus.school.trim() : "";
    const driverUid =
      typeof bus.driverId === "string" ? bus.driverId.trim() : "";

    if (!busSchool || !["male", "female"].includes(bus.gender)) {
      throw new HttpsError(
          "failed-precondition",
          "The bus school or gender information is incomplete.",
      );
    }

    if (!driverUid) {
      throw new HttpsError(
          "failed-precondition",
          "Assign a driver to this bus before creating a trip.",
      );
    }

    const driverDoc = await transaction.get(
        db.collection("users").doc(driverUid),
    );

    if (!driverDoc.exists || driverDoc.data().role !== "driver") {
      throw new HttpsError(
          "failed-precondition",
          "The bus driver account could not be verified.",
      );
    }

    const reservation = await transaction.get(reservationRef);

    if (reservation.exists) {
      throw new HttpsError(
          "already-exists",
          "A trip already exists for this bus, day, and direction.",
      );
    }

    const assignedStudents = await transaction.get(
        db.collection("students").where("busId", "==", normalizedBusId),
    );

    const expectedStudentIds = assignedStudents.docs.map((doc) => doc.id);
    const driverName = typeof driverDoc.data().name === "string" ?
      driverDoc.data().name : "";
    const now = FieldValue.serverTimestamp();

    transaction.create(reservationRef, {
      tripId: tripRef.id,
      busId: normalizedBusId,
      day: normalizedDay,
      direction,
      createdAt: now,
    });

    transaction.create(tripRef, {
      // Existing seer-parent fields (same names and meaning).
      busId: normalizedBusId,
      driverUid,
      day: normalizedDay,
      direction,
      status: "not_started",
      onboardCount: 0,
      startedAt: null,
      completedAt: null,
      isDemo: bus.isDemo === true,
      // New fields for Admin Trips and the tally safety protocol.
      phase: null,
      boardedCount: 0,
      alightedCount: 0,
      safetyStatus: "counts_match",
      scheduledTime: normalizedTime,
      busNumber: typeof bus.busNumber === "string" ? bus.busNumber : "",
      driverName,
      school: busSchool,
      gender: bus.gender,
      expectedStudentIds,
      createdAt: now,
      createdBy: request.auth.uid,
      startedBy: null,
      completedBy: null,
      updatedAt: now,
    });

    return {
      success: true,
      tripId: tripRef.id,
      expectedStudentCount: expectedStudentIds.length,
    };
  });
});

// ---------------------------------------------------------------------------
// Trip lifecycle: start, phase, complete, cancel.
// Uses the same shapes as the seer-parent backend so the parent app keeps
// working: buses.activeTripId, busLocations/{busId}, and transportEvents
// "trip_started" / "trip_completed" with SHA-256 document IDs.
// ---------------------------------------------------------------------------

const TRIP_PHASES = ["boarding", "on_route", "delayed", "arrived"];

// Allowed phase changes for the driver. ADMIN may set any phase, but only
// with a written reason that is stored in audit_logs.
const DRIVER_PHASE_TRANSITIONS = {
  boarding: ["on_route", "delayed"],
  on_route: ["delayed", "arrived"],
  delayed: ["on_route", "arrived"],
  arrived: [],
};

/**
 * Same deterministic event ID format as the seer-parent backend.
 *
 * @param {...string} parts Values to hash.
 * @return {string} SHA-256 hex digest.
 */
function eventKey(...parts) {
  return createHash("sha256").update(JSON.stringify(parts)).digest("hex");
}

/**
 * Validates a trip ID received from a client.
 *
 * @param {*} tripId Value to validate.
 * @return {string} Trimmed trip ID.
 */
function requireTripId(tripId) {
  const value = typeof tripId === "string" ? tripId.trim() : "";

  if (!value || value.length > 200 || value.includes("/")) {
    throw new HttpsError("invalid-argument", "A valid trip is required.");
  }

  return value;
}

/**
 * Validates an optional/required admin reason.
 *
 * @param {*} reason Value to validate.
 * @param {boolean} required Whether the reason is mandatory.
 * @return {string|null} Trimmed reason or null.
 */
function readReason(reason, required) {
  const value = typeof reason === "string" ? reason.trim() : "";

  if (!value) {
    if (required) {
      throw new HttpsError(
          "invalid-argument",
          "A reason is required for this administrative action.",
      );
    }
    return null;
  }

  if (value.length < 3 || value.length > 300) {
    throw new HttpsError(
        "invalid-argument",
        "The reason must be between 3 and 300 characters.",
    );
  }

  return value;
}

/**
 * Decides whether the caller may act on a trip, inside a transaction.
 * ADMIN may act on any trip. A driver may act only on a trip whose
 * driverUid is the caller AND whose bus is still assigned to the caller.
 *
 * @param {FirebaseFirestore.Transaction} transaction Active transaction.
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} uid Caller UID.
 * @param {Object} trip Trip data.
 * @param {Object|null} bus Bus data (may be null if missing).
 * @return {Promise<string>} "ADMIN" or "driver".
 */
async function getTripActorRole(transaction, db, uid, trip, bus) {
  const userDoc = await transaction.get(db.collection("users").doc(uid));
  const role = userDoc.exists ? userDoc.data().role : null;

  if (role === "ADMIN") {
    return "ADMIN";
  }

  if (
    role === "driver" &&
    trip.driverUid === uid &&
    bus &&
    bus.driverId === uid
  ) {
    return "driver";
  }

  throw new HttpsError(
      "permission-denied",
      "You are not allowed to manage this trip.",
  );
}

/**
 * Builds an audit log document for an administrative trip action.
 *
 * @param {Object} data Audit fields.
 * @return {Object} Audit log document.
 */
function tripAuditLog(data) {
  return {
    entity: "trip",
    createdAt: FieldValue.serverTimestamp(),
    ...data,
  };
}

/**
 * Starts a scheduled trip (not_started -> active, phase "boarding").
 * Caller: the trip's driver, or ADMIN (recorded in audit_logs).
 */
exports.startTrip = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  const tripId = requireTripId((request.data || {}).tripId);
  const tripRef = db.collection("trips").doc(tripId);

  const result = await db.runTransaction(async (transaction) => {
    // ---- reads ----
    const tripDoc = await transaction.get(tripRef);

    if (!tripDoc.exists) {
      throw new HttpsError("not-found", "The trip was not found.");
    }

    const trip = tripDoc.data();
    const busRef = db.collection("buses").doc(trip.busId);
    const busDoc = await transaction.get(busRef);
    const bus = busDoc.exists ? busDoc.data() : null;
    const role = await getTripActorRole(transaction, db, uid, trip, bus);

    if (trip.status !== "not_started") {
      throw new HttpsError(
          "failed-precondition",
          "Only a trip that has not started can be started.",
      );
    }

    if (trip.day !== riyadhDay(new Date())) {
      throw new HttpsError(
          "failed-precondition",
          "A trip can only be started on its scheduled day.",
      );
    }

    if (!bus || bus.driverId !== trip.driverUid) {
      throw new HttpsError(
          "failed-precondition",
          "The bus driver changed after the trip was created.",
      );
    }

    if (bus.activeTripId) {
      const currentDoc = await transaction.get(
          db.collection("trips").doc(String(bus.activeTripId)),
      );

      if (currentDoc.exists && currentDoc.data().status === "active") {
        throw new HttpsError(
            "failed-precondition",
            "This bus already has an active trip.",
        );
      }
    }

    const otherActive = await transaction.get(
        db.collection("trips")
            .where("busId", "==", trip.busId)
            .where("status", "==", "active")
            .limit(1),
    );

    if (!otherActive.empty) {
      throw new HttpsError(
          "failed-precondition",
          "This bus already has an active trip.",
      );
    }

    // ---- writes ----
    const now = FieldValue.serverTimestamp();

    transaction.update(tripRef, {
      status: "active",
      phase: "boarding",
      startedAt: now,
      startedBy: uid,
      boardedCount: 0,
      alightedCount: 0,
      onboardCount: 0,
      safetyStatus: "counts_match",
      updatedAt: now,
    });

    transaction.update(busRef, {activeTripId: tripId});
    transaction.delete(db.collection("busLocations").doc(trip.busId));

    transaction.create(
        db.collection("transportEvents").doc(eventKey(tripId, "start")),
        {
          tripId,
          busId: trip.busId,
          type: "trip_started",
          occurredAt: now,
          day: trip.day,
          source: role === "ADMIN" ? "admin" : "driver_app",
          actorUid: uid,
          isDemo: trip.isDemo === true,
        },
    );

    if (role === "ADMIN") {
      transaction.create(db.collection("audit_logs").doc(), tripAuditLog({
        action: "trip_started_by_admin",
        actorUid: uid,
        tripId,
        busId: trip.busId,
      }));
    }

    return {success: true, tripId};
  });

  // Notify parents after the trip start is committed (never blocks it).
  await safeNotify(() => notifyParentsForEvent(db, eventKey(tripId, "start")));

  return result;
});

/**
 * Changes the phase of an active trip (boarding / on_route / delayed /
 * arrived). It can never complete a trip.
 * Driver: only the allowed transitions. ADMIN: any phase, with a reason.
 */
exports.updateTripPhase = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  const data = request.data || {};
  const tripId = requireTripId(data.tripId);
  const phase = data.phase;

  if (!TRIP_PHASES.includes(phase)) {
    throw new HttpsError("invalid-argument", "A valid phase is required.");
  }

  const tripRef = db.collection("trips").doc(tripId);

  const result = await db.runTransaction(async (transaction) => {
    const tripDoc = await transaction.get(tripRef);

    if (!tripDoc.exists) {
      throw new HttpsError("not-found", "The trip was not found.");
    }

    const trip = tripDoc.data();
    const busDoc = await transaction.get(
        db.collection("buses").doc(trip.busId),
    );
    const bus = busDoc.exists ? busDoc.data() : null;
    const role = await getTripActorRole(transaction, db, uid, trip, bus);
    const reason = readReason(data.reason, role === "ADMIN");

    if (trip.status !== "active") {
      throw new HttpsError(
          "failed-precondition",
          "Only an active trip can change its phase.",
      );
    }

    if (trip.phase === phase) {
      return {success: true, unchanged: true};
    }

    if (role === "driver") {
      const allowed = DRIVER_PHASE_TRANSITIONS[trip.phase] || [];

      if (!allowed.includes(phase)) {
        throw new HttpsError(
            "failed-precondition",
            "This phase change is not allowed.",
        );
      }
    }

    const now = FieldValue.serverTimestamp();

    transaction.update(tripRef, {
      phase,
      phaseChangedAt: now,
      phaseChangedBy: uid,
      updatedAt: now,
    });

    if (role === "ADMIN") {
      transaction.create(db.collection("audit_logs").doc(), tripAuditLog({
        action: "trip_phase_changed_by_admin",
        actorUid: uid,
        tripId,
        busId: trip.busId,
        oldPhase: trip.phase || null,
        newPhase: phase,
        reason,
      }));
    }

    return {success: true, unchanged: false};
  });

  if (result && result.unchanged === false) {
    await safeNotify(() => notifyParentsForTripPhase(db, tripId));
  }

  return result;
});

/**
 * Confirms the bus is empty and completes the trip.
 *
 * Tally-Based Safety Protocol (deterministic, no AI, NO override):
 *   boardedCount == alightedCount AND onboardCount == 0 AND
 *   no student of this trip is still "on_bus".
 * If the check fails the trip stays active, safetyStatus becomes
 * "discrepancy", and one critical "tally_mismatch" alert is created.
 * Any extra request fields are ignored on purpose.
 */
exports.completeTrip = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  const tripId = requireTripId((request.data || {}).tripId);
  const tripRef = db.collection("trips").doc(tripId);

  const result = await db.runTransaction(async (transaction) => {
    // ---- reads ----
    const tripDoc = await transaction.get(tripRef);

    if (!tripDoc.exists) {
      throw new HttpsError("not-found", "The trip was not found.");
    }

    const trip = tripDoc.data();
    const busRef = db.collection("buses").doc(trip.busId);
    const busDoc = await transaction.get(busRef);
    const bus = busDoc.exists ? busDoc.data() : null;
    const role = await getTripActorRole(transaction, db, uid, trip, bus);

    if (trip.status === "completed") {
      return {completed: true, alreadyCompleted: true};
    }

    if (trip.status !== "active") {
      throw new HttpsError(
          "failed-precondition",
          "Only an active trip can be completed.",
      );
    }

    const stillOnBus = await transaction.get(
        db.collection("studentTransportState")
            .where("tripId", "==", tripId)
            .where("status", "==", "on_bus"),
    );

    const boarded = Number.isInteger(trip.boardedCount) ?
      trip.boardedCount : 0;
    const alighted = Number.isInteger(trip.alightedCount) ?
      trip.alightedCount : 0;
    const onboard = Number.isInteger(trip.onboardCount) ?
      trip.onboardCount : 0;
    const studentIds = stillOnBus.docs.map((doc) => doc.id);
    const now = FieldValue.serverTimestamp();

    // ---- safety check ----
    if (boarded !== alighted || onboard !== 0 || studentIds.length > 0) {
      if (trip.safetyStatus !== "discrepancy") {
        transaction.create(db.collection("alerts").doc(), {
          type: "tally_mismatch",
          severity: "critical",
          status: "open",
          busId: trip.busId,
          tripId,
          driverUid: trip.driverUid || null,
          school: trip.school || null,
          deviceId: null,
          studentIds,
          details: {
            boarded,
            alighted,
            onboard,
            difference: boarded - alighted,
          },
          createdBy: uid,
          createdAt: now,
        });
      }

      transaction.update(tripRef, {
        safetyStatus: "discrepancy",
        updatedAt: now,
      });

      return {
        completed: false,
        blocked: true,
        boarded,
        alighted,
        onboard,
        studentIds,
      };
    }

    // ---- complete ----
    transaction.update(tripRef, {
      status: "completed",
      safetyStatus: "counts_match",
      completedAt: now,
      completedBy: uid,
      busEmptyConfirmedBy: uid,
      updatedAt: now,
    });

    if (bus && bus.activeTripId === tripId) {
      transaction.update(busRef, {activeTripId: null});
    }

    transaction.delete(db.collection("busLocations").doc(trip.busId));

    transaction.create(
        db.collection("transportEvents").doc(eventKey(tripId, "finish")),
        {
          busId: trip.busId,
          tripId,
          type: "trip_completed",
          day: trip.day,
          occurredAt: now,
          source: role === "ADMIN" ? "admin" : "driver_app",
          actorUid: uid,
          isDemo: trip.isDemo === true,
        },
    );

    if (role === "ADMIN") {
      transaction.create(db.collection("audit_logs").doc(), tripAuditLog({
        action: "trip_completed_by_admin",
        actorUid: uid,
        tripId,
        busId: trip.busId,
        boarded,
        alighted,
      }));
    }

    return {completed: true, boarded, alighted};
  });

  if (result && result.completed === true) {
    await safeNotify(() =>
      notifyParentsForEvent(db, eventKey(tripId, "finish")));
  }

  return result;
});

/**
 * ADMIN cancels a trip that has not started. The trip is kept (never
 * deleted) and the action is recorded in audit_logs. The slot reservation
 * is released so a new trip can be created for the same bus/day/direction.
 */
exports.cancelTrip = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  await verifyBusAdmin(db, uid);

  const data = request.data || {};
  const tripId = requireTripId(data.tripId);
  const reason = readReason(data.reason, true);
  const tripRef = db.collection("trips").doc(tripId);

  return db.runTransaction(async (transaction) => {
    const tripDoc = await transaction.get(tripRef);

    if (!tripDoc.exists) {
      throw new HttpsError("not-found", "The trip was not found.");
    }

    const trip = tripDoc.data();

    if (trip.status !== "not_started") {
      throw new HttpsError(
          "failed-precondition",
          "Only a trip that has not started can be cancelled.",
      );
    }

    const reservationRef = getTripSlotReservationRef(
        db,
        trip.busId,
        trip.day,
        trip.direction,
    );
    const reservation = await transaction.get(reservationRef);
    const now = FieldValue.serverTimestamp();

    transaction.update(tripRef, {
      status: "cancelled",
      cancelledAt: now,
      cancelledBy: uid,
      cancelReason: reason,
      updatedAt: now,
    });

    if (reservation.exists && reservation.data().tripId === tripId) {
      transaction.delete(reservationRef);
    }

    transaction.create(db.collection("audit_logs").doc(), tripAuditLog({
      action: "trip_cancelled",
      actorUid: uid,
      tripId,
      busId: trip.busId,
      reason,
    }));

    return {success: true};
  });
});

// ---------------------------------------------------------------------------
// Hardware: ESP32-S3 + RC522 + NEO-6M (SEER_Hardware_Integration_README).
// The device only REPORTS scans and telemetry over HTTPS. The backend
// validates, decides boarding/alighting, updates counts, and raises alerts.
// The device never writes to Firestore and never decides safety.
// Event shapes match the seer-parent backend (transportEvents,
// studentTransportState, busLocations) so the parent app keeps working.
// ---------------------------------------------------------------------------

const RFID_PEPPER = defineSecret("RFID_PEPPER");

const MIN_GAP_BETWEEN_SCANS_MS = 2 * 60 * 1000;
const MAX_SCAN_AGE_MS = 6 * 60 * 60 * 1000;
const ENROLL_WINDOW_MS = 2 * 60 * 1000;
const OFFLINE_AFTER_MS = 3 * 60 * 1000;

/**
 * SHA-256 of a text value, as lowercase hex.
 *
 * @param {string} text Input text.
 * @return {string} Hex digest.
 */
function sha256Hex(text) {
  return createHash("sha256").update(text).digest("hex");
}

/**
 * Keyed hash of a wristband UID. Raw UIDs are never stored.
 *
 * @param {string} uid Upper-case hex UID.
 * @param {string} pepper Secret key.
 * @return {string} Hex digest used as rfid_assignments document ID.
 */
function hashCardUid(uid, pepper) {
  return createHmac("sha256", pepper).update(uid).digest("hex");
}

/**
 * Constant-time comparison of two 32-byte hex strings.
 *
 * @param {string} a First hex string.
 * @param {string} b Second hex string.
 * @return {boolean} True when equal.
 */
function safeHexEqual(a, b) {
  const left = Buffer.from(String(a || ""), "hex");
  const right = Buffer.from(String(b || ""), "hex");
  return left.length === 32 &&
    left.length === right.length &&
    timingSafeEqual(left, right);
}

/**
 * Converts a value to a finite number, or null.
 *
 * @param {*} value Input value.
 * @return {number|null} Number or null.
 */
function toNumberOrNull(value) {
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

/**
 * Converts a value to a rounded integer, or 0.
 *
 * @param {*} value Input value.
 * @return {number} Integer.
 */
function toInteger(value) {
  const number = Number(value);
  return Number.isFinite(number) ? Math.round(number) : 0;
}

/**
 * Builds an alert document. Alerts are written only by the backend.
 *
 * @param {Object} data Alert fields.
 * @return {Object} Alert document.
 */
function buildAlert(data) {
  return {
    status: "open",
    severity: "medium",
    busId: null,
    tripId: null,
    driverUid: null,
    school: null,
    deviceId: null,
    studentIds: [],
    details: {},
    ...data,
    createdAt: FieldValue.serverTimestamp(),
  };
}

/**
 * Authenticates a device from the x-device-id / x-device-key headers.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} req HTTPS request.
 * @return {Promise<Object|null>} Device {id, ref, data} or null.
 */
async function authenticateDevice(db, req) {
  const deviceId = String(req.get("x-device-id") || "");
  const deviceKey = String(req.get("x-device-key") || "");

  if (!/^[A-Za-z0-9_-]{3,64}$/.test(deviceId) || deviceKey.length < 32) {
    return null;
  }

  const deviceDoc = await db.collection("devices").doc(deviceId).get();

  if (!deviceDoc.exists) return null;

  const data = deviceDoc.data();

  if (data.status !== "active") return null;
  if (!safeHexEqual(sha256Hex(deviceKey), String(data.keyHash || ""))) {
    return null;
  }

  return {id: deviceId, ref: deviceDoc.ref, data};
}

/**
 * Returns today's active trip for a bus via buses.activeTripId (same rule
 * as the seer-parent backend), or null.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object|null} bus Bus data.
 * @param {string} busId Bus document ID.
 * @return {Promise<Object|null>} {id, ref, data} or null.
 */
async function findActiveTripForBus(db, bus, busId) {
  if (!bus || typeof bus.activeTripId !== "string" || !bus.activeTripId) {
    return null;
  }

  const tripDoc = await db.collection("trips").doc(bus.activeTripId).get();

  if (!tripDoc.exists) return null;

  const trip = tripDoc.data();

  if (
    trip.status !== "active" ||
    trip.busId !== busId ||
    trip.day !== riyadhDay(new Date())
  ) {
    return null;
  }

  return {id: tripDoc.id, ref: tripDoc.ref, data: trip};
}

/**
 * Links the scanned wristband to the student chosen by the admin.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} device Authenticated device.
 * @param {string} uidHash Keyed hash of the UID.
 * @param {string} uidMasked Masked UID for display.
 * @return {Promise<string>} Result code for the device.
 */
async function enrollCard(db, device, uidHash, uidMasked) {
  const {studentId} = device.data.enrollment;
  const adminUid = device.data.enrollment.adminUid || "manual";
  const cardRef = db.collection("rfid_assignments").doc(uidHash);
  const studentRef = db.collection("students").doc(studentId);

  return db.runTransaction(async (transaction) => {
    const [cardDoc, studentDoc] = await Promise.all([
      transaction.get(cardRef),
      transaction.get(studentRef),
    ]);

    if (!studentDoc.exists) {
      transaction.update(device.ref, {enrollment: FieldValue.delete()});
      return "ENROLL_FAILED";
    }

    if (
      cardDoc.exists &&
      cardDoc.data().status === "assigned" &&
      cardDoc.data().studentId !== studentId
    ) {
      return "CARD_IN_USE";
    }

    const now = FieldValue.serverTimestamp();
    const oldCardId = studentDoc.data().rfidAssignmentId;
    const replaced = Boolean(oldCardId) && oldCardId !== uidHash;

    if (replaced) {
      transaction.set(
          db.collection("rfid_assignments").doc(oldCardId),
          {
            status: "inactive",
            deactivatedAt: now,
            deactivatedReason: "replaced",
          },
          {merge: true},
      );
    }

    transaction.set(cardRef, {
      studentId,
      status: "assigned",
      uidMasked,
      assignedAt: now,
      assignedBy: adminUid,
      assignedViaDevice: device.id,
    }, {merge: true});

    transaction.update(studentRef, {
      rfidStatus: "assigned",
      rfidAssignmentId: uidHash,
      rfidMasked: uidMasked,
      updatedAt: now,
    });

    transaction.update(device.ref, {enrollment: FieldValue.delete()});

    transaction.create(db.collection("audit_logs").doc(), {
      entity: "rfid",
      action: replaced ? "rfid_replaced" : "rfid_assigned",
      actorUid: adminUid,
      studentId,
      oldRfidMasked: studentDoc.data().rfidMasked || null,
      newRfidMasked: uidMasked,
      deviceId: device.id,
      createdAt: now,
    });

    return "ENROLLED";
  });
}

/**
 * Records one boarding or alighting scan inside a transaction.
 * Counts are read and written inside the same transaction (no increment),
 * so a retried transaction can never double-count.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} params Scan parameters.
 * @return {Promise<Object>} Result code and follow-up alert flags.
 */
async function recordRideScan(db, params) {
  const {tripRef, tripId, busId, studentId, device, uidMasked} = params;
  const {scannedAt} = params;
  const source = params.source || "rfid";
  const studentRef = db.collection("students").doc(studentId);
  const stateRef = db.collection("studentTransportState").doc(studentId);

  return db.runTransaction(async (transaction) => {
    // ---- reads ----
    const tripDoc = await transaction.get(tripRef);
    const trip = tripDoc.exists ? tripDoc.data() : null;

    if (!trip || trip.status !== "active") {
      return {result: "NO_ACTIVE_TRIP"};
    }

    const absenceRef = db.collection("parentAbsences")
        .doc(eventKey(studentId, trip.day));
    const [studentDoc, stateDoc, absenceDoc] = await Promise.all([
      transaction.get(studentRef),
      transaction.get(stateRef),
      transaction.get(absenceRef),
    ]);

    const student = studentDoc.exists ? studentDoc.data() : null;
    const state = stateDoc.exists && stateDoc.data().tripId === tripId ?
      stateDoc.data() : null;

    if (
      state &&
      state.lastScanAt instanceof Timestamp &&
      scannedAt.toMillis() - state.lastScanAt.toMillis() <
        MIN_GAP_BETWEEN_SCANS_MS
    ) {
      return {result: "DUPLICATE"};
    }

    // ---- decide (deterministic) ----
    const boarding = !(state && state.status === "on_bus");
    let type = "boarding";
    let status = "on_bus";

    if (!boarding && trip.direction === "to_school") {
      type = "arrival";
      status = "arrived";
    } else if (!boarding) {
      type = "alighting";
      status = "off_bus";
    }

    const boarded = (Number.isInteger(trip.boardedCount) ?
      trip.boardedCount : 0) + (boarding ? 1 : 0);
    const alighted = (Number.isInteger(trip.alightedCount) ?
      trip.alightedCount : 0) + (boarding ? 0 : 1);
    const isDemo = student ? student.isDemo === true : false;
    const now = FieldValue.serverTimestamp();
    const boardedAt = boarding ? scannedAt : (state && state.boardedAt) ||
      null;
    const alightedAt = boarding ? null : scannedAt;

    // ---- writes ----
    const eventRef = db.collection("transportEvents").doc();

    transaction.create(eventRef, {
      eventId: eventRef.id,
      studentId,
      busId,
      tripId,
      type,
      day: trip.day,
      occurredAt: scannedAt,
      receivedAt: now,
      source,
      actorUid: null,
      deviceId: device.id,
      uidMasked,
      location: device.data.lastLocation || null,
      isDemo,
    });

    transaction.set(stateRef, {
      day: trip.day,
      busId,
      tripId,
      status,
      occurredAt: scannedAt,
      boardedAt,
      alightedAt,
      lastScanAt: scannedAt,
      isDemo,
    });

    if (student) {
      transaction.update(studentRef, {
        transportStatus: status,
        transportDay: trip.day,
        transportUpdatedAt: now,
        boardedAt,
        alightedAt,
      });
    }

    transaction.update(tripRef, {
      boardedCount: boarded,
      alightedCount: alighted,
      onboardCount: boarded - alighted,
      lastEventAt: now,
      updatedAt: now,
    });

    return {
      result: boarding ? "BOARDED" : "ALIGHTED",
      eventId: eventRef.id,
      trip,
      notAssignedToBus: !student || student.busId !== busId,
      absentBoarded: boarding && absenceDoc.exists,
    };
  });
}

/**
 * Processes one bracelet scan for a device in normal mode (not enrollment).
 * Shared by deviceScan (real ESP32) and simulateScan (admin simulator), so
 * both follow exactly the same rules: unknown card, no active trip, wrong
 * bus, absent student, duplicate window, counts and notifications.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} device {id, ref, data} of the bus device.
 * @param {Object} scan {card, uidMasked, scannedAt, source}.
 * @return {Promise<string>} Result code (BOARDED, ALIGHTED, ...).
 */
async function handleCardScan(db, device, scan) {
  const {card, uidMasked, scannedAt, source} = scan;
  const busId = typeof device.data.busId === "string" ?
    device.data.busId : "";

  if (!busId) {
    return "DEVICE_NOT_ASSIGNED";
  }

  if (!card || card.status !== "assigned") {
    await db.collection("alerts").add(buildAlert({
      type: "unknown_card",
      busId,
      deviceId: device.id,
      details: {uidMasked},
    }));
    return "UNKNOWN_CARD";
  }

  const studentId = card.studentId;
  const busDoc = await db.collection("buses").doc(busId).get();
  const bus = busDoc.exists ? busDoc.data() : null;
  const activeTrip = await findActiveTripForBus(db, bus, busId);

  if (!activeTrip) {
    // Never lose a scan silently: keep it for the admin to review.
    const batch = db.batch();
    batch.set(db.collection("unmatched_scans").doc(), {
      busId,
      deviceId: device.id,
      studentId,
      uidMasked,
      scannedAt,
      receivedAt: FieldValue.serverTimestamp(),
      reason: "no_active_trip",
    });
    batch.set(db.collection("alerts").doc(), buildAlert({
      type: "scan_without_active_trip",
      severity: "high",
      busId,
      deviceId: device.id,
      studentIds: [studentId],
    }));
    await batch.commit();
    return "NO_ACTIVE_TRIP";
  }

  const outcome = await recordRideScan(db, {
    tripRef: activeTrip.ref,
    tripId: activeTrip.id,
    busId,
    studentId,
    device,
    uidMasked,
    scannedAt,
    source,
  });

  if (outcome.notAssignedToBus || outcome.absentBoarded) {
    const batch = db.batch();
    const common = {
      busId,
      tripId: activeTrip.id,
      driverUid: outcome.trip.driverUid || null,
      school: outcome.trip.school || null,
      deviceId: device.id,
      studentIds: [studentId],
    };

    if (outcome.notAssignedToBus) {
      batch.set(db.collection("alerts").doc(), buildAlert({
        ...common,
        type: "student_not_assigned_to_bus",
      }));
    }

    if (outcome.absentBoarded) {
      batch.set(db.collection("alerts").doc(), buildAlert({
        ...common,
        type: "absent_student_boarded",
      }));
    }

    await batch.commit();
  }

  if (outcome.eventId) {
    await safeNotify(() => notifyParentsForEvent(db, outcome.eventId));
  }

  return outcome.result;
}

/**
 * ESP32 endpoint: one call per wristband tap.
 * Body: {"uid": "3A7F91A2", "ageMs": 0}
 */
exports.deviceScan = onRequest(
    {secrets: [RFID_PEPPER]},
    async (req, res) => {
      try {
        if (req.method !== "POST") {
          return res.status(405).json({result: "METHOD_NOT_ALLOWED"});
        }

        const db = getFirestore();
        const device = await authenticateDevice(db, req);

        if (!device) {
          return res.status(401).json({result: "UNAUTHORIZED"});
        }

        const body = req.body || {};
        const uid = String(body.uid || "").toUpperCase();

        if (!/^[0-9A-F]{8,20}$/.test(uid)) {
          return res.status(400).json({result: "BAD_REQUEST"});
        }

        const ageMs = Math.min(Math.max(toInteger(body.ageMs), 0),
            MAX_SCAN_AGE_MS);
        const scannedAt = Timestamp.fromMillis(Date.now() - ageMs);
        const uidHash = hashCardUid(uid, RFID_PEPPER.value());
        const uidMasked = `****${uid.slice(-4)}`;

        // 1) Enrollment mode: the next tap is linked to a student.
        const enrollment = device.data.enrollment;
        if (
          enrollment &&
          enrollment.expiresAt instanceof Timestamp &&
          enrollment.expiresAt.toMillis() > Date.now()
        ) {
          const result = await enrollCard(db, device, uidHash, uidMasked);
          return res.json({result});
        }

        // 2) Normal mode (shared with the admin simulator).
        const cardDoc = await db.collection("rfid_assignments")
            .doc(uidHash).get();
        const result = await handleCardScan(db, device, {
          card: cardDoc.exists ? cardDoc.data() : null,
          uidMasked,
          scannedAt,
          source: "rfid",
        });

        return res.json({result});
      } catch (error) {
        logger.error("deviceScan failed", error);
        return res.status(500).json({result: "SERVER_ERROR"});
      }
    },
);

/**
 * Applies one telemetry report (health + GPS) for a bus device. Shared by
 * deviceTelemetry (real ESP32) and simulateTelemetry (admin simulator).
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} device {id, ref, data} of the bus device.
 * @param {Object} body Telemetry fields (lat, lng, gpsFix, gpsOk, ...).
 * @param {string} source "device" or "simulator".
 * @return {Promise<Object>} {ok, tripActive, intervalSec}.
 */
async function processTelemetry(db, device, body, source) {
  const previous = device.data;
  const now = FieldValue.serverTimestamp();
  const lat = toNumberOrNull(body.lat);
  const lng = toNumberOrNull(body.lng);
  const gpsFix = body.gpsFix === true &&
    lat !== null && lng !== null &&
    Math.abs(lat) <= 90 && Math.abs(lng) <= 180 &&
    !(lat === 0 && lng === 0);
  const hdop = toNumberOrNull(body.hdop);

  const status = {
    online: true,
    lastSeenAt: now,
    rfidOk: body.rfidOk === true,
    gpsModuleOk: body.gpsOk === true,
    gpsFix,
    satellites: toInteger(body.satellites),
    wifiRssi: toInteger(body.wifiRssi),
    firmware: String(body.fw || "").slice(0, 20),
    uptimeSec: toInteger(body.uptimeSec),
    queuedScans: toInteger(body.queued),
  };

  let location = null;

  if (gpsFix) {
    location = {
      latitude: lat,
      longitude: lng,
      speedKmh: toNumberOrNull(body.speedKmh),
      courseDeg: toNumberOrNull(body.course),
      hdop,
      // Rough horizontal accuracy in meters for the parent app.
      accuracy: hdop === null ? 25 : Math.min(100, Math.max(1, hdop * 5)),
      at: Timestamp.now(),
    };
    status.lastLocation = location;
    status.lastGpsAt = now;
  }

  const busId = typeof previous.busId === "string" ? previous.busId : "";
  const busDoc = busId ?
    await db.collection("buses").doc(busId).get() : null;
  const bus = busDoc && busDoc.exists ? busDoc.data() : null;
  const trip = bus ? await findActiveTripForBus(db, bus, busId) : null;
  const batch = db.batch();

  batch.update(device.ref, status);

  // Only touch an existing bus; never create a placeholder bus.
  if (bus) {
    batch.update(busDoc.ref, {
      deviceOnline: true,
      gpsStatus: gpsFix ?
        "online" : (status.gpsModuleOk ? "no_fix" : "offline"),
      lastDeviceUpdateAt: now,
    });
  }

  if (trip && location) {
    // Same shape as the seer-parent updateLocation (parent map).
    batch.set(db.collection("busLocations").doc(busId), {
      busId,
      tripId: trip.id,
      latitude: lat,
      longitude: lng,
      accuracy: location.accuracy,
      updatedAt: now,
      source,
      deviceId: device.id,
    });

    batch.set(db.collection("gps_locations").doc(), {
      tripId: trip.id,
      busId,
      deviceId: device.id,
      ...location,
    });
  }

  const alertBase = {
    busId: busId || null,
    tripId: trip ? trip.id : null,
    driverUid: trip ? trip.data.driverUid || null : null,
    school: trip ? trip.data.school || null : null,
    deviceId: device.id,
  };

  // Alerts only on a state change (OK -> problem), never repeated.
  if (previous.rfidOk === true && !status.rfidOk) {
    batch.set(db.collection("alerts").doc(), buildAlert({
      ...alertBase,
      type: "rfid_reader_disconnected",
      severity: "high",
    }));
  }

  if (trip && previous.gpsFix === true && !gpsFix) {
    batch.set(db.collection("alerts").doc(), buildAlert({
      ...alertBase,
      type: "gps_signal_lost",
    }));
  }

  await batch.commit();

  return {
    ok: true,
    tripActive: Boolean(trip),
    intervalSec: trip ? 10 : 60,
  };
}

/**
 * ESP32 endpoint: periodic GPS + health report.
 * Body: {"rfidOk":true,"gpsOk":true,"gpsFix":true,"lat":24.71,
 *        "lng":46.67,"satellites":7,"hdop":1.2,"fw":"0.1.0", ...}
 */
exports.deviceTelemetry = onRequest(async (req, res) => {
  try {
    if (req.method !== "POST") {
      return res.status(405).json({ok: false});
    }

    const db = getFirestore();
    const device = await authenticateDevice(db, req);

    if (!device) {
      return res.status(401).json({ok: false});
    }

    const result = await processTelemetry(db, device, req.body || {},
        "device");

    return res.json(result);
  } catch (error) {
    logger.error("deviceTelemetry failed", error);
    return res.status(500).json({ok: false});
  }
});

/**
 * Every 5 minutes: devices silent for 3+ minutes are marked offline,
 * with one "device_offline" alert per transition.
 */
exports.checkDevicesOffline = onSchedule("every 5 minutes", async () => {
  const db = getFirestore();
  const cutoff = Timestamp.fromMillis(Date.now() - OFFLINE_AFTER_MS);
  const stale = await db.collection("devices")
      .where("lastSeenAt", "<", cutoff)
      .get();

  const batch = db.batch();
  let changes = 0;

  for (const doc of stale.docs) {
    const device = doc.data();

    if (device.online !== true) continue;

    batch.update(doc.ref, {online: false});

    if (typeof device.busId === "string" && device.busId) {
      const busRef = db.collection("buses").doc(device.busId);
      const busDoc = await busRef.get();

      if (busDoc.exists) {
        batch.update(busRef, {deviceOnline: false, gpsStatus: "offline"});
      }
    }

    batch.set(db.collection("alerts").doc(), buildAlert({
      type: "device_offline",
      severity: "high",
      busId: device.busId || null,
      deviceId: doc.id,
    }));
    changes++;
  }

  if (changes > 0) {
    await batch.commit();
  }
});

/**
 * ADMIN: the next wristband tapped on this device (within 2 minutes) is
 * linked to the chosen student.
 */
exports.startRfidEnrollment = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  await verifyBusAdmin(db, request.auth.uid);

  const {studentId, deviceId} = request.data || {};

  if (
    typeof studentId !== "string" || !studentId.trim() ||
    studentId.includes("/") ||
    typeof deviceId !== "string" ||
    !/^[A-Za-z0-9_-]{3,64}$/.test(deviceId)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "studentId and deviceId are required.",
    );
  }

  const [studentDoc, deviceDoc] = await Promise.all([
    db.collection("students").doc(studentId.trim()).get(),
    db.collection("devices").doc(deviceId).get(),
  ]);

  if (!studentDoc.exists) {
    throw new HttpsError("not-found", "Student not found.");
  }

  if (!deviceDoc.exists || deviceDoc.data().status !== "active") {
    throw new HttpsError("not-found", "Active device not found.");
  }

  await deviceDoc.ref.update({
    enrollment: {
      studentId: studentId.trim(),
      adminUid: request.auth.uid,
      expiresAt: Timestamp.fromMillis(Date.now() + ENROLL_WINDOW_MS),
    },
  });

  return {success: true, expiresInSec: ENROLL_WINDOW_MS / 1000};
});

// ---------------------------------------------------------------------------
// Safety & Alerts (Admin)
// ---------------------------------------------------------------------------

const ALERT_ACTIONS = {
  acknowledge: {from: ["open"], to: "acknowledged"},
  resolve: {from: ["open", "acknowledged"], to: "resolved"},
};

/**
 * ADMIN handles an alert: "acknowledge" (open -> acknowledged) or
 * "resolve" (open/acknowledged -> resolved, note required).
 * Only the handling fields are written; the alert evidence (type, details,
 * studentIds, tripId, createdAt) is never changed. Resolving an alert does
 * NOT unlock trip completion: completeTrip still enforces the tally rule.
 */
exports.handleAlert = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  await verifyBusAdmin(db, uid);

  const data = request.data || {};
  const alertId = typeof data.alertId === "string" ?
    data.alertId.trim() : "";
  const action = ALERT_ACTIONS[data.action];

  if (
    !alertId || alertId.length > 200 || alertId.includes("/") || !action
  ) {
    throw new HttpsError(
        "invalid-argument",
        "A valid alert and action are required.",
    );
  }

  const note = readReason(data.note, data.action === "resolve");
  const alertRef = db.collection("alerts").doc(alertId);

  return db.runTransaction(async (transaction) => {
    const alertDoc = await transaction.get(alertRef);

    if (!alertDoc.exists) {
      throw new HttpsError("not-found", "The alert was not found.");
    }

    const alert = alertDoc.data();
    const currentStatus = alert.status || "open";

    if (!action.from.includes(currentStatus)) {
      throw new HttpsError(
          "failed-precondition",
          "This alert cannot be changed from its current status.",
      );
    }

    const now = FieldValue.serverTimestamp();
    const update = {status: action.to, updatedAt: now};

    if (action.to === "acknowledged") {
      update.acknowledgedAt = now;
      update.acknowledgedBy = uid;
      if (note) update.acknowledgeNote = note;
    } else {
      update.resolvedAt = now;
      update.resolvedBy = uid;
      update.resolutionNote = note;
    }

    transaction.update(alertRef, update);

    transaction.create(db.collection("audit_logs").doc(), {
      entity: "alert",
      action: action.to === "resolved" ? "alert_resolved" :
        "alert_acknowledged",
      actorUid: uid,
      alertId,
      alertType: alert.type || null,
      tripId: alert.tripId || null,
      busId: alert.busId || null,
      oldStatus: currentStatus,
      newStatus: action.to,
      note: note || null,
      createdAt: now,
    });

    return {success: true, status: action.to};
  });
});

// ---------------------------------------------------------------------------
// SEER AI for Admin (assistive only).
// The backend builds an AGGREGATED, anonymised summary (counts per status,
// per alert type, per bus number, device health). No student or parent
// names, phone numbers, GPS coordinates, or RFID identifiers are sent.
// The AI cannot perform actions or change data, and never decides safety.
// ---------------------------------------------------------------------------

const OPENAI_API_KEY = defineSecret("OPENAI_API_KEY");
const AI_MODEL = "gpt-5-mini";
const AI_SUMMARY_DAYS = 7;

const SEER_ADMIN_AI_INSTRUCTIONS = [
  "You are SEER AI, an assistant inside the Admin Dashboard of the SEER",
  "Smart School Bus Safety and Tracking System.",
  "Always answer in clear, professional Arabic (Modern Standard Arabic).",
  "Use ONLY the JSON summary provided in the input. If the data does not",
  "contain the answer, say so clearly and do not guess or invent numbers.",
  "You are assistive only: you summarise, explain, and draft text.",
  "You never decide whether a bus or a trip is safe, never authorise trip",
  "completion, never override the Tally-Based Safety Protocol",
  "(boarded == alighted), and never change, create, or delete data.",
  "If asked to take an action (complete a trip, resolve an alert, edit",
  "data), explain that the admin must do it from the matching dashboard",
  "section and that safety rules are enforced by the system, not by AI.",
  "The summary is anonymised: do not ask for student names, phone numbers,",
  "addresses, exact GPS locations, or RFID identifiers.",
  "Keep answers concise and use short bullet points when listing items.",
].join(" ");

/**
 * Builds the anonymised operational summary sent to the AI.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @return {Promise<Object>} Aggregated summary.
 */
async function buildAdminAiSummary(db) {
  const now = new Date();
  const today = riyadhDay(now);
  const fromDate = new Date(now.getTime() -
    (AI_SUMMARY_DAYS - 1) * 86400000);
  const fromDay = riyadhDay(fromDate);
  const fromInstant = Timestamp.fromMillis(Date.parse(`${fromDay}T00:00:00Z`) -
    3 * 3600000);

  const [busesSnap, tripsSnap, alertsSnap, devicesSnap] = await Promise.all([
    db.collection("buses").get(),
    db.collection("trips")
        .where("day", ">=", fromDay)
        .where("day", "<=", today)
        .get(),
    db.collection("alerts").where("createdAt", ">=", fromInstant).get(),
    db.collection("devices").get(),
  ]);

  const busNumber = {};
  busesSnap.forEach((doc) => {
    busNumber[doc.id] = String(doc.data().busNumber || "unknown");
  });

  const increment = (map, key) => {
    map[key] = (map[key] || 0) + 1;
  };

  const tally = new Set();
  const alertsByType = {};
  const alertsBySeverity = {};
  const alertsByStatus = {};
  const openAlertsByType = {};
  alertsSnap.forEach((doc) => {
    const alert = doc.data();
    const status = alert.status || "open";
    increment(alertsByType, alert.type || "unknown");
    increment(alertsBySeverity, alert.severity || "medium");
    increment(alertsByStatus, status);
    if (status === "open") increment(openAlertsByType, alert.type);
    if (alert.type === "tally_mismatch" && alert.tripId) {
      tally.add(alert.tripId);
    }
  });

  const tripsByStatus = {};
  const tripsByDay = {};
  const perBus = {};
  const activeTrips = [];
  tripsSnap.forEach((doc) => {
    const trip = doc.data();
    const status = trip.status || "unknown";
    const bus = busNumber[trip.busId] || "unknown";
    increment(tripsByStatus, status);
    increment(tripsByDay, trip.day || "unknown");

    if (!perBus[bus]) {
      perBus[bus] = {
        trips: 0,
        completed: 0,
        cancelled: 0,
        withTallyMismatch: 0,
        totalBoarded: 0,
      };
    }
    const row = perBus[bus];
    row.trips++;
    if (status === "completed") row.completed++;
    if (status === "cancelled") row.cancelled++;
    if (tally.has(doc.id) || trip.safetyStatus === "discrepancy") {
      row.withTallyMismatch++;
    }
    row.totalBoarded += Number.isInteger(trip.boardedCount) ?
      trip.boardedCount : 0;

    if (status === "active") {
      activeTrips.push({
        bus,
        direction: trip.direction || null,
        phase: trip.phase || null,
        boarded: trip.boardedCount || 0,
        alighted: trip.alightedCount || 0,
        onboard: trip.onboardCount || 0,
        safetyStatus: trip.safetyStatus || null,
      });
    }
  });

  const devices = [];
  devicesSnap.forEach((doc) => {
    const device = doc.data();
    devices.push({
      bus: busNumber[device.busId] || "unassigned",
      online: device.online === true,
      rfidReaderOk: device.rfidOk === true,
      gpsFix: device.gpsFix === true,
    });
  });

  return {
    period: {from: fromDay, to: today, timezone: "Asia/Riyadh"},
    totals: {
      buses: busesSnap.size,
      tripsInPeriod: tripsSnap.size,
      alertsInPeriod: alertsSnap.size,
      tripsWithTallyMismatch: tally.size,
    },
    tripsByStatus,
    tripsByDay,
    perBus,
    activeTripsNow: activeTrips,
    alertsByType,
    alertsBySeverity,
    alertsByStatus,
    openAlertsByType,
    devices,
    glossary: {
      tripStatus: "not_started, active, completed, cancelled",
      tripPhase: "boarding, on_route, delayed, arrived",
      alertTypes: "tally_mismatch (boarded != alighted), unknown_card, " +
        "scan_without_active_trip, student_not_assigned_to_bus, " +
        "absent_student_boarded, rfid_reader_disconnected, " +
        "gps_signal_lost, device_offline",
      alertStatus: "open, acknowledged, resolved",
    },
  };
}

/**
 * ADMIN asks SEER AI a question about the system. Read-only and assistive.
 * Input: {message: string, history?: [{role: "user"|"assistant", text}]}
 */
exports.seerAdminAi = onCall(
    {secrets: [OPENAI_API_KEY], timeoutSeconds: 60, maxInstances: 3},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "You must sign in first.");
      }

      const db = getFirestore();
      await verifyBusAdmin(db, request.auth.uid);

      const data = request.data || {};
      const message = typeof data.message === "string" ?
        data.message.trim() : "";

      if (!message || message.length > 1000) {
        throw new HttpsError(
            "invalid-argument",
            "The question must be between 1 and 1000 characters.",
        );
      }

      // Up to 6 previous turns, text only, for a natural conversation.
      const history = Array.isArray(data.history) ?
        data.history
            .filter((turn) => turn &&
              (turn.role === "user" || turn.role === "assistant") &&
              typeof turn.text === "string")
            .slice(-6)
            .map((turn) => ({
              role: turn.role,
              content: turn.text.slice(0, 2000),
            })) :
        [];

      const summary = await buildAdminAiSummary(db);

      try {
        const client = new OpenAI({apiKey: OPENAI_API_KEY.value()});
        const response = await client.responses.create({
          model: AI_MODEL,
          instructions: SEER_ADMIN_AI_INSTRUCTIONS,
          input: [
            {
              role: "user",
              content: "SEER anonymised summary (JSON):\n" +
                JSON.stringify(summary),
            },
            ...history,
            {role: "user", content: message},
          ],
        });

        const answer = String(response.output_text || "").trim();

        if (!answer) {
          throw new Error("Empty AI response");
        }

        return {
          success: true,
          answer,
          period: summary.period,
        };
      } catch (error) {
        logger.error("seerAdminAi failed", error);
        throw new HttpsError(
            "unavailable",
            "SEER AI is not available right now. Please try again later.",
        );
      }
    },
);

// ---------------------------------------------------------------------------
// SEER AI for Drivers (help with using SEER only).
// The driver assistant receives NO Firestore data at all: no student or
// parent names, phone numbers, GPS coordinates, RFID identifiers, or trip
// records. It only explains how the SEER driver app and its safety rules
// work, from the fixed guide below. It cannot perform actions, and it never
// decides safety or unlocks trip completion.
// ---------------------------------------------------------------------------

const SEER_DRIVER_AI_GUIDE = [
  "SEER driver app guide:",
  "- Tabs: Home, Students, Trip, SEER AI, My Account.",
  "- Home shows the assigned bus, the current trip, the expected, absent,",
  "boarded, alighted and on-bus counts, and today's absent students.",
  "- Absent students are marked by their parents for the day; the driver",
  "does not need to wait for them at their stop.",
  "- Start trip: open the Trip tab, check the summary, press Start trip and",
  "confirm. A trip can only start on its scheduled day.",
  "- Trip states: not started, boarding, on route, delayed, arrived,",
  "completed. From boarding the driver can go to on route or delayed; from",
  "on route to delayed or arrived; from delayed to on route or arrived.",
  "- RFID: each student taps a bracelet on the bus reader. The first tap",
  "records boarding and the next tap records getting off. Repeated taps",
  "within two minutes are ignored. Scans appear automatically in the app;",
  "the driver never enters boarding or alighting manually.",
  "- If a bracelet is not recognised or the reader is disconnected, the",
  "administration receives an alert; the driver should contact the school.",
  "- Tally safety protocol: the trip can be completed only when the",
  "boarded count equals the alighted count and nobody is still on the bus.",
  "- Confirm bus empty appears after the trip state is arrived. If the",
  "counts do not match, the system refuses to complete the trip, shows the",
  "students who did not get off, and alerts the administration. The driver",
  "must check the bus and make sure every listed student taps off. Nobody",
  "can override this rule, including SEER AI.",
  "- Students tab lists the bus students by school with today's status:",
  "absent, on the bus, got off, not boarded yet.",
  "- My Account shows the profile and bus, sends a password reset link by",
  "email, and allows logout.",
].join(" ");

const SEER_DRIVER_AI_INSTRUCTIONS = [
  "You are SEER AI, a help assistant inside the SEER school bus driver app.",
  "Always answer in simple, clear Arabic (Modern Standard Arabic).",
  "Answer ONLY questions about using the SEER driver app and its",
  "procedures, using the guide provided. For any other topic, politely say",
  "that you only help with the SEER system.",
  "You have no access to live data: you do not know which students are on",
  "the bus, the current counts, or trip status. Tell the driver to check",
  "the Trip or Students tab for live information.",
  "You never decide whether a student boarded or got off, whether a trip",
  "is safe, or whether it can be completed. You never override or weaken",
  "the Tally-Based Safety Protocol and never suggest a way around it.",
  "If asked to perform an action (start or complete a trip, change counts),",
  "explain that the driver must use the app buttons and that the system",
  "enforces the safety rules.",
  "For any emergency, tell the driver to stop safely and contact the",
  "school administration or emergency services.",
  "The driver may be operating a bus: keep answers short (at most about",
  "5 short lines or bullet points) and practical.",
  "Do not ask for student names, phone numbers, addresses, locations, or",
  "bracelet identifiers.",
  SEER_DRIVER_AI_GUIDE,
].join(" ");

/**
 * Driver asks SEER AI how to use the SEER system. No Firestore data is
 * sent to the AI provider. Read-only and assistive.
 * Input: {message: string, history?: [{role: "user"|"assistant", text}]}
 */
exports.seerDriverAi = onCall(
    {secrets: [OPENAI_API_KEY], timeoutSeconds: 60, maxInstances: 3},
    async (request) => {
      if (!request.auth) {
        throw new HttpsError("unauthenticated", "You must sign in first.");
      }

      const db = getFirestore();
      const userDoc = await db.collection("users")
          .doc(request.auth.uid).get();
      const role = userDoc.exists ? userDoc.data().role : null;

      if (role !== "driver") {
        throw new HttpsError(
            "permission-denied",
            "Only drivers can use the driver assistant.",
        );
      }

      const data = request.data || {};
      const message = typeof data.message === "string" ?
        data.message.trim() : "";

      if (!message || message.length > 500) {
        throw new HttpsError(
            "invalid-argument",
            "The question must be between 1 and 500 characters.",
        );
      }

      const history = Array.isArray(data.history) ?
        data.history
            .filter((turn) => turn &&
              (turn.role === "user" || turn.role === "assistant") &&
              typeof turn.text === "string")
            .slice(-6)
            .map((turn) => ({
              role: turn.role,
              content: turn.text.slice(0, 1500),
            })) :
        [];

      try {
        const client = new OpenAI({apiKey: OPENAI_API_KEY.value()});
        const response = await client.responses.create({
          model: AI_MODEL,
          instructions: SEER_DRIVER_AI_INSTRUCTIONS,
          input: [...history, {role: "user", content: message}],
        });

        const answer = String(response.output_text || "").trim();

        if (!answer) {
          throw new Error("Empty AI response");
        }

        return {success: true, answer};
      } catch (error) {
        logger.error("seerDriverAi failed", error);
        throw new HttpsError(
            "unavailable",
            "SEER AI is not available right now. Please try again later.",
        );
      }
    },
);

// ---------------------------------------------------------------------------
// First-time / one-time students ("trip guests").
// A student without a wristband who rides once. The driver records the
// minimum information; the guest is linked to ONE trip only (no permanent
// student and no RFID assignment). Guest boarding and alighting change the
// trip counts, so the Tally-Based Safety Protocol in completeTrip covers
// guests automatically: a trip cannot be completed while a guest is still
// on the bus. Every action is recorded in audit_logs.
// ---------------------------------------------------------------------------

const MAX_GUESTS_PER_TRIP = 10;

/**
 * Validates a guest text field.
 *
 * @param {*} value Raw value.
 * @param {string} label Field name for the error message.
 * @param {number} min Minimum length (0 = optional).
 * @param {number} max Maximum length.
 * @return {string|null} Trimmed value, or null when optional and empty.
 */
function readGuestText(value, label, min, max) {
  const text = typeof value === "string" ? value.trim() : "";

  if (!text && min === 0) return null;

  if (text.length < Math.max(min, 1) || text.length > max) {
    throw new HttpsError(
        "invalid-argument",
        `The ${label} must be between ${Math.max(min, 1)} and ${max} ` +
        "characters.",
    );
  }

  return text;
}

/**
 * Loads an active trip of today that the caller drives, inside a
 * transaction. Only the trip's own driver may record guests.
 *
 * @param {FirebaseFirestore.Transaction} transaction Active transaction.
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} uid Caller UID.
 * @param {string} tripId Trip ID.
 * @return {Promise<Object>} {ref, data}.
 */
async function loadDriverActiveTrip(transaction, db, uid, tripId) {
  const tripRef = db.collection("trips").doc(tripId);
  const tripDoc = await transaction.get(tripRef);

  if (!tripDoc.exists) {
    throw new HttpsError("not-found", "The trip was not found.");
  }

  const trip = tripDoc.data();
  const busDoc = await transaction.get(
      db.collection("buses").doc(trip.busId),
  );
  const bus = busDoc.exists ? busDoc.data() : null;
  const role = await getTripActorRole(transaction, db, uid, trip, bus);

  if (role !== "driver") {
    throw new HttpsError(
        "permission-denied",
        "Only the trip driver can record first-time students.",
    );
  }

  if (trip.status !== "active" || trip.day !== riyadhDay(new Date())) {
    throw new HttpsError(
        "failed-precondition",
        "Only an active trip can record first-time students.",
    );
  }

  return {ref: tripRef, data: trip};
}

/**
 * Driver records the boarding of a first-time student without a wristband.
 * Input: {tripId, name, school?, grade?, stop?}
 */
exports.recordGuestBoarding = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  const data = request.data || {};
  const tripId = requireTripId(data.tripId);
  const name = readGuestText(data.name, "name", 2, 60);
  const school = readGuestText(data.school, "school", 0, 80);
  const grade = readGuestText(data.grade, "grade", 0, 40);
  const stop = readGuestText(data.stop, "stop", 0, 80);

  return db.runTransaction(async (transaction) => {
    // ---- reads ----
    const trip = await loadDriverActiveTrip(transaction, db, uid, tripId);
    const guestCount = Number.isInteger(trip.data.guestCount) ?
      trip.data.guestCount : 0;

    if (trip.data.phase === "arrived") {
      throw new HttpsError(
          "failed-precondition",
          "Guests cannot board after the trip has arrived.",
      );
    }

    if (guestCount >= MAX_GUESTS_PER_TRIP) {
      throw new HttpsError(
          "resource-exhausted",
          "The maximum number of first-time students was reached.",
      );
    }

    // ---- decide ----
    const boarded = (Number.isInteger(trip.data.boardedCount) ?
      trip.data.boardedCount : 0) + 1;
    const alighted = Number.isInteger(trip.data.alightedCount) ?
      trip.data.alightedCount : 0;
    const now = FieldValue.serverTimestamp();
    const occurredAt = Timestamp.now();
    const isDemo = trip.data.isDemo === true;

    // ---- writes ----
    const guestRef = db.collection("tripGuests").doc();
    const eventRef = db.collection("transportEvents").doc();

    transaction.create(guestRef, {
      tripId,
      busId: trip.data.busId,
      day: trip.data.day,
      name,
      school,
      grade,
      stop,
      status: "on_bus",
      boardedAt: occurredAt,
      alightedAt: null,
      createdBy: uid,
      createdAt: now,
      updatedAt: now,
      isDemo,
    });

    transaction.create(eventRef, {
      eventId: eventRef.id,
      guestId: guestRef.id,
      guestName: name,
      busId: trip.data.busId,
      tripId,
      type: "boarding",
      day: trip.data.day,
      occurredAt,
      receivedAt: now,
      source: "driver_app",
      actorUid: uid,
      isDemo,
    });

    transaction.update(trip.ref, {
      boardedCount: boarded,
      alightedCount: alighted,
      onboardCount: boarded - alighted,
      guestCount: guestCount + 1,
      lastEventAt: now,
      updatedAt: now,
    });

    transaction.create(db.collection("audit_logs").doc(), tripAuditLog({
      action: "guest_boarded",
      actorUid: uid,
      tripId,
      busId: trip.data.busId,
      guestId: guestRef.id,
    }));

    return {success: true, guestId: guestRef.id};
  });
});

/**
 * Driver records that a first-time student got off the bus. Guests have no
 * wristband, so this is the only way their alighting is recorded.
 * Input: {tripId, guestId}
 */
exports.recordGuestAlighting = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  const data = request.data || {};
  const tripId = requireTripId(data.tripId);
  const guestId = requireTripId(data.guestId);
  const guestRef = db.collection("tripGuests").doc(guestId);

  return db.runTransaction(async (transaction) => {
    // ---- reads ----
    const trip = await loadDriverActiveTrip(transaction, db, uid, tripId);
    const guestDoc = await transaction.get(guestRef);

    if (!guestDoc.exists || guestDoc.data().tripId !== tripId) {
      throw new HttpsError(
          "not-found",
          "The first-time student was not found.",
      );
    }

    if (guestDoc.data().status !== "on_bus") {
      throw new HttpsError(
          "failed-precondition",
          "This first-time student already got off the bus.",
      );
    }

    // ---- decide ----
    const toSchool = trip.data.direction === "to_school";
    const boarded = Number.isInteger(trip.data.boardedCount) ?
      trip.data.boardedCount : 0;
    const alighted = (Number.isInteger(trip.data.alightedCount) ?
      trip.data.alightedCount : 0) + 1;
    const now = FieldValue.serverTimestamp();
    const occurredAt = Timestamp.now();
    const isDemo = trip.data.isDemo === true;

    // ---- writes ----
    const eventRef = db.collection("transportEvents").doc();

    transaction.update(guestRef, {
      status: toSchool ? "arrived" : "off_bus",
      alightedAt: occurredAt,
      updatedAt: now,
    });

    transaction.create(eventRef, {
      eventId: eventRef.id,
      guestId,
      guestName: guestDoc.data().name || null,
      busId: trip.data.busId,
      tripId,
      type: toSchool ? "arrival" : "alighting",
      day: trip.data.day,
      occurredAt,
      receivedAt: now,
      source: "driver_app",
      actorUid: uid,
      isDemo,
    });

    transaction.update(trip.ref, {
      boardedCount: boarded,
      alightedCount: alighted,
      onboardCount: boarded - alighted,
      lastEventAt: now,
      updatedAt: now,
    });

    transaction.create(db.collection("audit_logs").doc(), tripAuditLog({
      action: "guest_alighted",
      actorUid: uid,
      tripId,
      busId: trip.data.busId,
      guestId,
    }));

    return {success: true};
  });
});

// ---------------------------------------------------------------------------
// Parent management (admin only): edit and delete parent accounts.
// ---------------------------------------------------------------------------

/**
 * Verifies that the caller is ADMIN.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} request Callable request.
 * @return {Promise<string>} Admin UID.
 */
async function requireAdminCaller(db, request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const adminDoc = await db.collection("users").doc(request.auth.uid).get();

  if (!adminDoc.exists || adminDoc.data().role !== "ADMIN") {
    throw new HttpsError(
        "permission-denied",
        "Administrator access is required.",
    );
  }

  return request.auth.uid;
}

/**
 * Loads a parent profile or throws not-found.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {*} parentId Raw parent UID.
 * @return {Promise<Object>} {id, ref, data, studentIds}.
 */
async function loadParent(db, parentId) {
  if (typeof parentId !== "string" || !parentId.trim() ||
      parentId.length > 128 || parentId.includes("/")) {
    throw new HttpsError("invalid-argument", "A valid parent ID is required.");
  }

  const ref = db.collection("users").doc(parentId.trim());
  const doc = await ref.get();

  if (!doc.exists || doc.data().role !== "parent") {
    throw new HttpsError(
        "not-found",
        "The parent account could not be found.",
    );
  }

  const data = doc.data();
  const ids = new Set();

  if (Array.isArray(data.studentIds)) {
    for (const id of data.studentIds) {
      if (typeof id === "string" && id) ids.add(id);
    }
  }
  if (typeof data.studentId === "string" && data.studentId) {
    ids.add(data.studentId);
  }

  return {id: ref.id, ref, data, studentIds: [...ids]};
}

/**
 * Admin edits a parent's name, mobile number and linked children.
 * Input: {parentId, name, phone, studentIds}
 */
exports.updateParent = onCall(async (request) => {
  const db = getFirestore();
  const adminUid = await requireAdminCaller(db, request);
  const data = request.data || {};
  const parent = await loadParent(db, data.parentId);

  const name = typeof data.name === "string" ? data.name.trim() : "";
  const phone = normalizeSaudiPhone(data.phone);
  const studentIds = data.studentIds;
  // Optional: omitted or unchanged keeps the current email.
  const oldEmail = typeof parent.data.email === "string" ?
    parent.data.email.trim().toLowerCase() : "";
  const email = typeof data.email === "string" && data.email.trim() ?
    data.email.trim().toLowerCase() : oldEmail;
  const emailChanged = email !== oldEmail;

  if (
    !name ||
    name.length > 150 ||
    !phone ||
    (emailChanged && (email.length > 254 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))) ||
    !Array.isArray(studentIds) ||
    studentIds.length === 0 ||
    studentIds.length > 100 ||
    studentIds.some((id) => typeof id !== "string" || !id.trim() ||
      id.includes("/"))
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Enter a valid name, Saudi mobile number, and 1 to 100 students.",
    );
  }

  const uniqueIds = [...new Set(studentIds.map((id) => id.trim()))];
  const studentDocs = await db.getAll(
      ...uniqueIds.map((id) => db.collection("students").doc(id)),
  );

  if (studentDocs.some((doc) => !doc.exists)) {
    throw new HttpsError(
        "not-found",
        "One or more selected students could not be found.",
    );
  }

  await assertPhoneNotUsed(db, phone, parent.id);

  // The sign-in email lives in Firebase Auth: change it there first so the
  // profile never shows an email the parent cannot sign in with.
  if (emailChanged) {
    try {
      await getAuth().updateUser(parent.id, {email});
    } catch (error) {
      if (error.code === "auth/email-already-exists") {
        throw new HttpsError(
            "already-exists",
            "An account with this email already exists.",
        );
      }
      if (error.code === "auth/invalid-email") {
        throw new HttpsError("invalid-argument", "Enter a valid email.");
      }
      throw error;
    }
  }

  const before = new Set(parent.studentIds);
  const after = new Set(uniqueIds);
  const now = FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.update(parent.ref, {
    name,
    phone,
    studentIds: uniqueIds,
    studentId: uniqueIds[0],
    ...(emailChanged ? {email} : {}),
    updatedAt: now,
  });

  batch.create(db.collection("audit_logs").doc(), {
    entity: "parent",
    action: "parent_updated",
    actorUid: adminUid,
    parentId: parent.id,
    nameChanged: name !== parent.data.name,
    phoneChanged: phone !== parent.data.phone,
    emailChanged,
    addedStudentIds: uniqueIds.filter((id) => !before.has(id)),
    removedStudentIds: parent.studentIds.filter((id) => !after.has(id)),
    createdAt: now,
  });

  try {
    await batch.commit();
  } catch (error) {
    if (emailChanged && oldEmail) {
      // Roll the Auth email back so Auth and the profile stay in step.
      await getAuth().updateUser(parent.id, {email: oldEmail})
          .catch((rollback) =>
            logger.error("Parent email rollback failed", rollback));
    }
    throw error;
  }

  try {
    await getAuth().updateUser(parent.id, {displayName: name});
  } catch (error) {
    // The profile is the source of truth; the Auth display name is cosmetic.
    logger.warn("Parent Auth display name update failed", error);
  }

  return {success: true, parentId: parent.id};
});

/**
 * Admin deletes a parent account together with the children linked to it
 * (e.g. the family moved to another school).
 * - A child also linked to ANOTHER parent is kept (only unlinked).
 * - Deletion is refused while a linked child is on a bus in an active trip.
 * - Transport history (transportEvents, trips, alerts) is kept for audit.
 * Input: {parentId}
 */
exports.deleteParent = onCall(async (request) => {
  const db = getFirestore();
  const adminUid = await requireAdminCaller(db, request);
  const parent = await loadParent(db, (request.data || {}).parentId);

  // ---- which children can be deleted ----
  const deleteIds = [];
  const keptIds = [];

  for (const studentId of parent.studentIds) {
    const [multi, single] = await Promise.all([
      db.collection("users")
          .where("studentIds", "array-contains", studentId).get(),
      db.collection("users").where("studentId", "==", studentId).get(),
    ]);
    const otherParent = [...multi.docs, ...single.docs]
        .some((doc) => doc.id !== parent.id);

    (otherParent ? keptIds : deleteIds).push(studentId);
  }

  const studentDocs = deleteIds.length ? await db.getAll(
      ...deleteIds.map((id) => db.collection("students").doc(id)),
  ) : [];
  const stateDocs = deleteIds.length ? await db.getAll(
      ...deleteIds.map((id) =>
        db.collection("studentTransportState").doc(id)),
  ) : [];

  // ---- safety: never delete a child who is on a bus right now ----
  for (const state of stateDocs) {
    if (!state.exists || state.data().status !== "on_bus") continue;

    const tripId = state.data().tripId;
    const tripDoc = typeof tripId === "string" && tripId ?
      await db.collection("trips").doc(tripId).get() : null;

    if (tripDoc && tripDoc.exists && tripDoc.data().status === "active") {
      throw new HttpsError(
          "failed-precondition",
          "A linked child is on a bus in an active trip. Try again after " +
          "the trip is completed.",
      );
    }
  }

  // ---- Auth first: the account can no longer sign in ----
  try {
    await getAuth().deleteUser(parent.id);
  } catch (error) {
    if (error.code !== "auth/user-not-found") {
      logger.error("Parent Authentication deletion failed", error);
      throw new HttpsError(
          "internal",
          "Could not delete the parent's Authentication account.",
      );
    }
  }

  // ---- Firestore cleanup (one atomic batch) ----
  const now = FieldValue.serverTimestamp();
  const batch = db.batch();
  const busIds = new Set();

  for (const studentDoc of studentDocs) {
    if (!studentDoc.exists) continue;

    const student = studentDoc.data();

    if (typeof student.busId === "string" && student.busId) {
      busIds.add(student.busId);
    }

    if (typeof student.rfidAssignmentId === "string" &&
        student.rfidAssignmentId) {
      batch.set(
          db.collection("rfid_assignments").doc(student.rfidAssignmentId),
          {
            status: "inactive",
            deactivatedAt: now,
            deactivatedReason: "student_deleted",
          },
          {merge: true},
      );
    }

    batch.delete(studentDoc.ref);
    batch.delete(db.collection("studentTransportState").doc(studentDoc.id));
  }

  // Remove deleted children from trips that have not started yet.
  for (const busId of busIds) {
    const upcoming = await db.collection("trips")
        .where("busId", "==", busId)
        .where("status", "==", "not_started")
        .get();

    for (const trip of upcoming.docs) {
      batch.update(trip.ref, {
        expectedStudentIds: FieldValue.arrayRemove(...deleteIds),
        updatedAt: now,
      });
    }
  }

  batch.delete(parent.ref);
  batch.delete(db.collection("parentPreferences").doc(parent.id));
  batch.delete(db.collection("parentProfiles").doc(parent.id));

  batch.create(db.collection("audit_logs").doc(), {
    entity: "parent",
    action: "parent_deleted",
    actorUid: adminUid,
    parentId: parent.id,
    deletedStudentIds: deleteIds,
    keptStudentIds: keptIds,
    createdAt: now,
  });

  await batch.commit();

  // Parent-only subcollections (notifications, bus access anchors).
  await Promise.all([
    db.recursiveDelete(db.collection("parentNotifications").doc(parent.id)),
    db.recursiveDelete(db.collection("parentBusAccess").doc(parent.id)),
  ]);

  return {
    success: true,
    parentId: parent.id,
    deletedStudents: deleteIds.length,
    keptStudents: keptIds.length,
  };
});

// ---------------------------------------------------------------------------
// Parent app (read-only overview + mark absence).
// The parent sees ONLY their own children. Every value comes from the
// backend; the parent app never writes transport data. The bus location is
// returned only while the child's bus has an active trip.
// ---------------------------------------------------------------------------

/**
 * Loads the signed-in parent's profile and linked child IDs.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} request Callable request.
 * @return {Promise<Object>} {uid, data, childIds}.
 */
async function requireParentCaller(db, request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must sign in first.");
  }

  const doc = await db.collection("users").doc(request.auth.uid).get();

  if (!doc.exists || doc.data().role !== "parent") {
    throw new HttpsError(
        "permission-denied",
        "Only parent accounts can use this service.",
    );
  }

  const data = doc.data();
  const ids = new Set();

  if (Array.isArray(data.studentIds)) {
    for (const id of data.studentIds) {
      if (typeof id === "string" && id) ids.add(id);
    }
  }
  if (typeof data.studentId === "string" && data.studentId) {
    ids.add(data.studentId);
  }

  return {uid: request.auth.uid, data, childIds: [...ids]};
}

/**
 * Converts a Firestore Timestamp to epoch milliseconds (or null).
 *
 * @param {*} value Possible Timestamp.
 * @return {number|null} Milliseconds.
 */
function toMillis(value) {
  return value && typeof value.toMillis === "function" ?
    value.toMillis() : null;
}

/**
 * Picks the trip to show: active, else next not started, else the latest
 * completed trip of the day.
 *
 * @param {Array<FirebaseFirestore.QueryDocumentSnapshot>} trips Trips.
 * @return {FirebaseFirestore.QueryDocumentSnapshot|null} Chosen trip.
 */
function pickParentTrip(trips) {
  const sorted = [...trips].sort((a, b) =>
    String(a.data().scheduledTime || "")
        .localeCompare(String(b.data().scheduledTime || "")));

  return sorted.find((t) => t.data().status === "active") ||
    sorted.find((t) => t.data().status === "not_started") ||
    [...sorted].reverse().find((t) => t.data().status === "completed") ||
    null;
}

/**
 * Parent home data: for each linked child, the student, bus, driver
 * contact, today's trip, the child's status, boarding/alighting times,
 * absence, and the live bus location while the trip is active.
 * Input: none.
 */
exports.getParentOverview = onCall(async (request) => {
  const db = getFirestore();
  const parent = await requireParentCaller(db, request);
  const day = riyadhDay(new Date());
  const busCache = new Map();

  /**
   * Loads (once per bus) the bus, driver contact, today's trip and the
   * live location.
   *
   * @param {string} busId Bus ID.
   * @return {Promise<Object|null>} Bus block or null.
   */
  async function loadBus(busId) {
    if (busCache.has(busId)) return busCache.get(busId);

    const promise = (async () => {
      const busDoc = await db.collection("buses").doc(busId).get();
      if (!busDoc.exists) return null;

      const bus = busDoc.data();
      const [driverDoc, tripsSnap, locationDoc] = await Promise.all([
        typeof bus.driverId === "string" && bus.driverId ?
          db.collection("users").doc(bus.driverId).get() : null,
        db.collection("trips")
            .where("busId", "==", busId)
            .where("day", "==", day)
            .get(),
        db.collection("busLocations").doc(busId).get(),
      ]);

      const driver = driverDoc && driverDoc.exists &&
        driverDoc.data().role === "driver" ? driverDoc.data() : null;
      const tripDoc = pickParentTrip(tripsSnap.docs);
      const trip = tripDoc ? tripDoc.data() : null;

      let location = null;
      if (trip && trip.status === "active" && locationDoc.exists) {
        const loc = locationDoc.data();
        const updatedAt = toMillis(loc.updatedAt);
        const fresh = updatedAt !== null &&
          Date.now() - updatedAt < 10 * 60 * 1000;

        if (loc.tripId === tripDoc.id && fresh &&
            typeof loc.latitude === "number" &&
            typeof loc.longitude === "number") {
          location = {
            latitude: loc.latitude,
            longitude: loc.longitude,
            accuracy: typeof loc.accuracy === "number" ? loc.accuracy : null,
            updatedAt,
          };
        }
      }

      return {
        busId,
        busNumber: bus.busNumber || null,
        route: bus.route || null,
        school: bus.school || null,
        driverName: driver ? driver.name || null : null,
        driverPhone: driver ? driver.phone || null : null,
        trip: trip ? {
          tripId: tripDoc.id,
          status: trip.status || null,
          phase: trip.phase || null,
          direction: trip.direction || null,
          scheduledTime: trip.scheduledTime || null,
          startedAt: toMillis(trip.startedAt),
          completedAt: toMillis(trip.completedAt),
        } : null,
        location,
      };
    })();

    busCache.set(busId, promise);
    return promise;
  }

  const children = await Promise.all(parent.childIds.map(async (id) => {
    const [studentDoc, stateDoc, absenceDoc] = await Promise.all([
      db.collection("students").doc(id).get(),
      db.collection("studentTransportState").doc(id).get(),
      db.collection("parentAbsences").doc(eventKey(id, day)).get(),
    ]);

    if (!studentDoc.exists) return null;

    const student = studentDoc.data();
    const state = stateDoc.exists && stateDoc.data().day === day ?
      stateDoc.data() : null;
    const busId = typeof student.busId === "string" && student.busId ?
      student.busId : null;
    const bus = busId ? await loadBus(busId) : null;

    return {
      studentId: id,
      name: student.name || null,
      school: student.school || null,
      grade: student.grade || null,
      gender: student.gender || null,
      absentToday: absenceDoc.exists,
      status: state ? state.status || null : null,
      boardedAt: state ? toMillis(state.boardedAt) : null,
      alightedAt: state ? toMillis(state.alightedAt) : null,
      lastUpdateAt: state ? toMillis(state.occurredAt) : null,
      bus,
    };
  }));

  return {
    success: true,
    day,
    parentName: parent.data.name || null,
    parentPhone: parent.data.phone || null,
    parentEmail: parent.data.email || null,
    children: children.filter(Boolean),
  };
});

/**
 * Parent marks a child as not using school transport TODAY.
 * Compatible with the existing absence checks (deviceScan and the driver
 * app read parentAbsences/{eventKey(studentId, day)}).
 * Refused once the child has boarded today or the bus trip has started.
 * Input: {studentId}
 */
exports.markParentAbsence = onCall(async (request) => {
  const db = getFirestore();
  const parent = await requireParentCaller(db, request);
  const data = request.data || {};
  const studentId = typeof data.studentId === "string" ?
    data.studentId.trim() : "";

  if (!studentId || !parent.childIds.includes(studentId)) {
    throw new HttpsError(
        "permission-denied",
        "This student is not linked to your account.",
    );
  }

  const day = riyadhDay(new Date());
  const absenceRef = db.collection("parentAbsences")
      .doc(eventKey(studentId, day));
  const studentRef = db.collection("students").doc(studentId);
  const stateRef = db.collection("studentTransportState").doc(studentId);

  return db.runTransaction(async (transaction) => {
    // ---- reads ----
    const [studentDoc, absenceDoc, stateDoc] = await Promise.all([
      transaction.get(studentRef),
      transaction.get(absenceRef),
      transaction.get(stateRef),
    ]);

    if (!studentDoc.exists) {
      throw new HttpsError("not-found", "The student was not found.");
    }

    if (absenceDoc.exists) {
      return {success: true, day, alreadyMarked: true};
    }

    const student = studentDoc.data();
    const busId = typeof student.busId === "string" ? student.busId : "";

    if (!busId) {
      throw new HttpsError(
          "failed-precondition",
          "The student is not assigned to a bus.",
      );
    }

    const busDoc = await transaction.get(db.collection("buses").doc(busId));
    const bus = busDoc.exists ? busDoc.data() : {};
    const tripDoc = typeof bus.activeTripId === "string" && bus.activeTripId ?
      await transaction.get(db.collection("trips").doc(bus.activeTripId)) :
      null;

    const state = stateDoc.exists ? stateDoc.data() : null;
    const rodeToday = state && state.day === day &&
      ["on_bus", "off_bus", "arrived"].includes(state.status);
    const tripRunning = tripDoc && tripDoc.exists &&
      tripDoc.data().status === "active" && tripDoc.data().day === day;

    if (rodeToday || tripRunning) {
      throw new HttpsError(
          "failed-precondition",
          "The trip has started or the student already boarded today.",
      );
    }

    // ---- writes ----
    const now = FieldValue.serverTimestamp();
    const isDemo = student.isDemo === true;

    transaction.create(absenceRef, {
      studentId,
      day,
      busId,
      driverUid: typeof bus.driverId === "string" ? bus.driverId : null,
      createdBy: parent.uid,
      createdAt: now,
      status: "absent",
      source: "parent_app",
      isDemo,
    });

    transaction.set(stateRef, {
      day,
      busId,
      tripId: null,
      status: "absent",
      occurredAt: Timestamp.now(),
      isDemo,
    });

    transaction.create(db.collection("audit_logs").doc(), {
      entity: "student",
      action: "absence_marked",
      actorUid: parent.uid,
      studentId,
      busId,
      day,
      createdAt: now,
    });

    return {success: true, day, alreadyMarked: false};
  });
});

// ---------------------------------------------------------------------------
// Parent notifications (in-app). Written by the backend into
// parentNotifications/{parentUid}/items/{id}; the parent app only reads
// them (existing rules: own items, own children only). Notifications are
// written right after the trip/scan transaction commits (Cloud Functions
// cannot run in the database region me-central2, so no Firestore triggers),
// and a notification failure never blocks the trip or the scan.
// ---------------------------------------------------------------------------

/**
 * Finds the parents of the given students.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Array<string>} studentIds Student IDs.
 * @return {Promise<Map<string, Array<string>>>} parentUid -> child IDs.
 */
async function findParentsOfStudents(db, studentIds) {
  const wanted = new Set(studentIds.filter((id) => typeof id === "string"));
  const result = new Map();
  const ids = [...wanted];

  for (let i = 0; i < ids.length; i += 30) {
    const chunk = ids.slice(i, i + 30);
    const [multi, single] = await Promise.all([
      db.collection("users")
          .where("studentIds", "array-contains-any", chunk).get(),
      db.collection("users").where("studentId", "in", chunk).get(),
    ]);

    for (const doc of [...multi.docs, ...single.docs]) {
      const data = doc.data();
      if (data.role !== "parent") continue;

      const linked = new Set(Array.isArray(data.studentIds) ?
        data.studentIds : []);
      if (typeof data.studentId === "string") linked.add(data.studentId);

      const children = result.get(doc.id) || [];
      for (const id of chunk) {
        if (linked.has(id) && !children.includes(id)) children.push(id);
      }
      if (children.length) result.set(doc.id, children);
    }
  }

  return result;
}

/**
 * Students expected on a trip who are not marked absent that day.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Object} trip Trip data.
 * @return {Promise<Array<string>>} Student IDs.
 */
async function presentTripStudents(db, trip) {
  const expected = Array.isArray(trip.expectedStudentIds) ?
    trip.expectedStudentIds.filter((id) => typeof id === "string") : [];
  if (!expected.length || typeof trip.day !== "string") return expected;

  const absences = await db.getAll(...expected.map((id) =>
    db.collection("parentAbsences").doc(eventKey(id, trip.day))));

  return expected.filter((_, index) => !absences[index].exists);
}

/**
 * Writes one notification per parent, honouring preferences and never
 * overwriting an existing item (idempotent on retries).
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Map<string, Array<string>>} parents parentUid -> child IDs.
 * @param {string} itemId Notification document ID.
 * @param {string} category boarding | alighting | tripUpdates.
 * @param {function(string): Object} build Builds content for a child ID.
 * @return {Promise<number>} Number of notifications written.
 */
async function writeParentNotifications(db, parents, itemId, category,
    build) {
  const parentIds = [...parents.keys()];
  if (!parentIds.length) return 0;

  const prefsDocs = await db.getAll(...parentIds.map((uid) =>
    db.collection("parentPreferences").doc(uid)));
  const itemRefs = parentIds.map((uid) => db.collection("parentNotifications")
      .doc(uid).collection("items").doc(itemId));
  const existing = await db.getAll(...itemRefs);

  const batch = db.batch();
  let written = 0;

  parentIds.forEach((uid, index) => {
    const prefs = prefsDocs[index].exists ? prefsDocs[index].data() : {};
    // Default ON; only an explicit false turns a category off.
    if (prefs.notificationsEnabled === false || prefs[category] === false) {
      return;
    }
    if (existing[index].exists) return;

    const childId = parents.get(uid)[0];
    batch.set(itemRefs[index], {
      ...build(childId),
      studentId: childId,
      category,
      read: false,
      createdAt: FieldValue.serverTimestamp(),
    });
    written += 1;
  });

  if (written) await batch.commit();
  return written;
}

/**
 * Creates parent notifications for one transport event (RFID boarding /
 * alighting / arrival, trip started, trip completed). Reads the event by
 * ID, so callers only pass the ID after their transaction committed.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} eventId transportEvents document ID.
 * @return {Promise<void>}
 */
async function notifyParentsForEvent(db, eventId) {
  const eventDoc = await db.collection("transportEvents").doc(eventId).get();
  if (!eventDoc.exists) return;

  const data = eventDoc.data();
  const type = data.type;
  const base = {
    type,
    tripId: data.tripId || null,
    busId: data.busId || null,
    day: data.day || null,
    occurredAt: data.occurredAt || FieldValue.serverTimestamp(),
  };

  // ---- a child's own boarding / getting off ----
  if (["boarding", "alighting", "arrival"].includes(type)) {
    const studentId = typeof data.studentId === "string" ?
      data.studentId : "";
    if (!studentId) return; // first-time guests have no parent account

    const parents = await findParentsOfStudents(db, [studentId]);
    const studentDoc = await db.collection("students").doc(studentId).get();
    const student = studentDoc.exists ? studentDoc.data() : {};
    const name = student.name ? String(student.name) : "الطالب";
    // Arabic verb agreement with the student's gender.
    const female = student.gender === "female";
    const category = type === "boarding" ? "boarding" : "alighting";
    const text = {
      boarding: [
        female ? "صعود الطالبة" : "صعود الطالب",
        `${name} ${female ? "صعدت" : "صعد"} الحافلة.`,
      ],
      alighting: [
        female ? "نزول الطالبة" : "نزول الطالب",
        `تم تسجيل نزول ${name} من الحافلة.`,
      ],
      arrival: [
        "وصول إلى المدرسة",
        `${female ? "وصلت" : "وصل"} ${name} إلى المدرسة.`,
      ],
    }[type];

    await writeParentNotifications(db, parents, eventId, category,
        () => ({...base, title: text[0], body: text[1]}));
    return;
  }

  // ---- trip started / completed (parents of present students) ----
  if (type !== "trip_started" && type !== "trip_completed") return;
  if (typeof data.tripId !== "string" || !data.tripId) return;

  const tripDoc = await db.collection("trips").doc(data.tripId).get();
  if (!tripDoc.exists) return;

  const trip = tripDoc.data();
  const students = await presentTripStudents(db, trip);
  const parents = await findParentsOfStudents(db, students);
  const destination = trip.direction === "to_home" ?
    "إلى المنزل" : "إلى المدرسة";
  const bus = trip.busNumber ? ` ${trip.busNumber}` : "";
  const text = type === "trip_started" ?
    ["بدء الرحلة", `بدأت الحافلة${bus} الرحلة ${destination}.`] :
    ["اكتمال الرحلة", `تم إكمال رحلة الحافلة${bus} بنجاح.`];

  await writeParentNotifications(db, parents, eventId, "tripUpdates",
      () => ({...base, title: text[0], body: text[1]}));
}

/**
 * Creates parent notifications for the current phase of an active trip
 * (on route, delayed, arrived).
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {string} tripId Trip ID.
 * @return {Promise<void>}
 */
async function notifyParentsForTripPhase(db, tripId) {
  const tripDoc = await db.collection("trips").doc(tripId).get();
  if (!tripDoc.exists) return;

  const trip = tripDoc.data();
  const texts = {
    on_route: ["الحافلة في الطريق", "الحافلة في الطريق"],
    delayed: ["تأخير الحافلة", "الحافلة متأخرة عن موعدها."],
    arrived: ["وصول الحافلة", "وصلت الحافلة"],
  };
  if (trip.status !== "active" || !texts[trip.phase]) return;

  const destination = trip.direction === "to_home" ?
    "إلى المنزل" : "إلى المدرسة";
  const [title] = texts[trip.phase];
  const bus = trip.busNumber ? ` ${trip.busNumber}` : "";
  const fullBody = {
    on_route: `الحافلة${bus} في الطريق ${destination}.`,
    delayed: `الحافلة${bus} متأخرة عن موعدها.`,
    arrived: `وصلت الحافلة${bus} ${destination}.`,
  }[trip.phase];
  const changedAt = trip.phaseChangedAt &&
    typeof trip.phaseChangedAt.toMillis === "function" ?
    trip.phaseChangedAt.toMillis() : Date.now();

  const students = await presentTripStudents(db, trip);
  const parents = await findParentsOfStudents(db, students);

  await writeParentNotifications(
      db,
      parents,
      `phase_${tripId}_${trip.phase}_${changedAt}`,
      "tripUpdates",
      () => ({
        type: `phase_${trip.phase}`,
        tripId,
        busId: trip.busId || null,
        day: trip.day || null,
        occurredAt: trip.phaseChangedAt || Timestamp.now(),
        title,
        body: fullBody,
      }),
  );
}

/**
 * Runs a notification task without ever failing the main action: the
 * trip/scan has already been committed when this runs.
 *
 * @param {function(): Promise<void>} task Notification task.
 * @return {Promise<void>}
 */
async function safeNotify(task) {
  try {
    await task();
  } catch (error) {
    logger.error("Parent notification failed", error);
  }
}

/**
 * Parent marks notifications as read (the app cannot write them).
 * Input: {ids?: string[]} or {all: true}
 */
exports.markParentNotificationsRead = onCall(async (request) => {
  const db = getFirestore();
  const parent = await requireParentCaller(db, request);
  const data = request.data || {};
  const items = db.collection("parentNotifications")
      .doc(parent.uid).collection("items");

  let refs = [];

  if (data.all === true) {
    const unread = await items.where("read", "==", false).limit(300).get();
    refs = unread.docs.map((doc) => doc.ref);
  } else if (Array.isArray(data.ids)) {
    const ids = data.ids
        .filter((id) => typeof id === "string" && id && !id.includes("/"))
        .slice(0, 100);
    if (ids.length) {
      const docs = await db.getAll(...ids.map((id) => items.doc(id)));
      refs = docs.filter((doc) => doc.exists && doc.data().read !== true)
          .map((doc) => doc.ref);
    }
  } else {
    throw new HttpsError("invalid-argument", "Provide ids or all.");
  }

  if (refs.length) {
    const batch = db.batch();
    const now = FieldValue.serverTimestamp();
    for (const ref of refs) batch.update(ref, {read: true, readAt: now});
    await batch.commit();
  }

  return {success: true, updated: refs.length};
});

/**
 * Parent saves notification preferences (the app cannot write Firestore).
 * Input: {notificationsEnabled, boarding, alighting, tripUpdates} booleans.
 */
exports.saveParentPreferences = onCall(async (request) => {
  const db = getFirestore();
  const parent = await requireParentCaller(db, request);
  const data = request.data || {};
  const keys = ["notificationsEnabled", "boarding", "alighting", "tripUpdates"];

  if (keys.some((key) => typeof data[key] !== "boolean")) {
    throw new HttpsError(
        "invalid-argument",
        "All notification preferences must be true or false.",
    );
  }

  const preferences = Object.fromEntries(keys.map((key) => [key, data[key]]));

  await db.collection("parentPreferences").doc(parent.uid).set({
    ...preferences,
    language: "ar",
    updatedAt: FieldValue.serverTimestamp(),
  }, {merge: true});

  return {success: true, preferences};
});

// ---------------------------------------------------------------------------
// SEER AI for Parents.
// Privacy: the AI provider receives ONLY a pseudonymised summary of the
// caller's own children ("الطالب 1", "الطالب 2", ...): today's status,
// boarding/alighting times, absence, bus number and trip state. Never
// names, phone numbers, emails, locations, wristband IDs, or any other
// family's data. The app maps "الطالب N" back to the child's name on the
// device. The assistant cannot take actions and never decides safety.
// ---------------------------------------------------------------------------

const SEER_PARENT_AI_GUIDE = [
  "SEER parent app guide:",
  "- Tabs: Home (الرئيسية), My Children (أبنائي), Notifications",
  "(الإشعارات), SEER AI, My Account (حسابي).",
  "- Home shows today's transport summary, an important update and the",
  "children cards with their status.",
  "- My Children: tap a child to open Student Details: status, boarding and",
  "alighting times, trip state, the driver's name and a call button.",
  "- Mark absent (تسجيل غياب): in Student Details, for today only, before",
  "the trip starts and before the child boards. The driver sees it",
  "immediately and does not wait for the child.",
  "- Track bus (تتبع الحافلة): the bus appears on the map only while the",
  "trip is active, refreshed every few seconds, with the trip progress.",
  "- Notifications: boarding, getting off/arrival, trip started, on the way,",
  "delayed, arrived, trip completed. Filter by child and by period; tap to",
  "read; mark all as read.",
  "- Notification settings are in My Account (boarding, alighting, trip",
  "updates). Password reset link and logout are also there.",
  "- Safety: a trip can only be completed when every child who boarded has",
  "tapped off; otherwise the school administration is alerted. Nobody can",
  "override this rule.",
  "- There is no chat with the driver; the call button is for necessary",
  "cases only.",
].join(" ");

const SEER_PARENT_AI_INSTRUCTIONS = [
  "You are SEER AI, a help assistant inside the SEER school bus parent app.",
  "Always answer in simple, warm Arabic (Modern Standard Arabic).",
  "Help only with the parent's own children's school transport and with",
  "using the SEER parent app. For other topics, politely say you only help",
  "with school transport in SEER.",
  "You receive a summary of the parent's children for today. Children are",
  "named exactly \"الطالب 1\", \"الطالب 2\", etc. Always refer to a child",
  "using exactly that label (the app replaces it with the real name).",
  "Never invent information that is not in the summary. If something is",
  "not known (for example the exact location or arrival time), say so and",
  "point to the right screen (تتبع الحافلة, الإشعارات, أبنائي).",
  "You cannot perform actions (mark absence, change settings, contact the",
  "driver); explain which button in the app does it.",
  "You never decide whether a child is safe, never override or weaken the",
  "Tally-Based Safety Protocol, and never suggest a way around it.",
  "For emergencies, tell the parent to contact the school or emergency",
  "services immediately.",
  "Keep answers short (at most about 5 short lines).",
  "Do not ask for names, phone numbers, addresses or locations.",
  SEER_PARENT_AI_GUIDE,
].join(" ");

/**
 * Builds the pseudonymised summary of the caller's children for today.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {Array<string>} childIds Linked student IDs (order = labels).
 * @param {string} day Riyadh day YYYY-MM-DD.
 * @return {Promise<string>} Summary text.
 */
async function buildParentAiSummary(db, childIds, day) {
  const toTime = (millis) => {
    if (millis === null) return null;
    const riyadh = new Date(millis + 3 * 60 * 60 * 1000);
    return riyadh.toISOString().slice(11, 16);
  };
  const tripCache = new Map();
  const lines = [`Today (Asia/Riyadh): ${day}.`];

  for (let i = 0; i < childIds.length; i += 1) {
    const id = childIds[i];
    const [studentDoc, stateDoc, absenceDoc] = await Promise.all([
      db.collection("students").doc(id).get(),
      db.collection("studentTransportState").doc(id).get(),
      db.collection("parentAbsences").doc(eventKey(id, day)).get(),
    ]);
    if (!studentDoc.exists) continue;

    const student = studentDoc.data();
    const state = stateDoc.exists && stateDoc.data().day === day ?
      stateDoc.data() : null;
    const busId = typeof student.busId === "string" ? student.busId : "";

    let bus = null;
    if (busId) {
      if (!tripCache.has(busId)) {
        tripCache.set(busId, (async () => {
          const [busDoc, trips] = await Promise.all([
            db.collection("buses").doc(busId).get(),
            db.collection("trips").where("busId", "==", busId)
                .where("day", "==", day).get(),
          ]);
          const tripDoc = pickParentTrip(trips.docs);
          return {
            busNumber: busDoc.exists ? busDoc.data().busNumber || null : null,
            trip: tripDoc ? tripDoc.data() : null,
          };
        })());
      }
      bus = await tripCache.get(busId);
    }

    const info = {
      label: `الطالب ${i + 1}`,
      gender: student.gender || null,
      absentToday: absenceDoc.exists,
      status: state ? state.status || null : "no movement today",
      boardedAt: state ? toTime(toMillis(state.boardedAt)) : null,
      alightedAt: state ? toTime(toMillis(state.alightedAt)) : null,
      busNumber: bus ? bus.busNumber : null,
      trip: bus && bus.trip ? {
        status: bus.trip.status || null,
        phase: bus.trip.phase || null,
        direction: bus.trip.direction || null,
        scheduledTime: bus.trip.scheduledTime || null,
      } : "no trip today",
    };
    lines.push(JSON.stringify(info));
  }

  if (lines.length === 1) lines.push("No children are linked.");
  return lines.join("\n");
}

/**
 * Parent asks SEER AI about their children's transport or the app.
 * Input: {message: string, history?: [{role, text}]}
 * Output: {success, answer, labels: [{label, studentId}]}
 */
exports.seerParentAi = onCall(
    {secrets: [OPENAI_API_KEY], timeoutSeconds: 60, maxInstances: 3},
    async (request) => {
      const db = getFirestore();
      const parent = await requireParentCaller(db, request);
      const data = request.data || {};
      const message = typeof data.message === "string" ?
        data.message.trim() : "";

      if (!message || message.length > 500) {
        throw new HttpsError(
            "invalid-argument",
            "The question must be between 1 and 500 characters.",
        );
      }

      const history = Array.isArray(data.history) ?
        data.history
            .filter((turn) => turn &&
              (turn.role === "user" || turn.role === "assistant") &&
              typeof turn.text === "string")
            .slice(-6)
            .map((turn) => ({
              role: turn.role,
              content: turn.text.slice(0, 1500),
            })) :
        [];

      const childIds = parent.childIds.slice(0, 9);
      const day = riyadhDay(new Date());
      const summary = await buildParentAiSummary(db, childIds, day);

      try {
        const client = new OpenAI({apiKey: OPENAI_API_KEY.value()});
        const response = await client.responses.create({
          model: AI_MODEL,
          instructions: SEER_PARENT_AI_INSTRUCTIONS,
          input: [
            {role: "user", content: `Children summary:\n${summary}`},
            ...history,
            {role: "user", content: message},
          ],
        });

        const answer = String(response.output_text || "").trim();
        if (!answer) throw new Error("Empty AI response");

        return {
          success: true,
          answer,
          labels: childIds.map((id, index) => ({
            label: `الطالب ${index + 1}`,
            studentId: id,
          })),
        };
      } catch (error) {
        logger.error("seerParentAi failed", error);
        throw new HttpsError(
            "unavailable",
            "SEER AI is not available right now. Please try again later.",
        );
      }
    },
);

// ---------------------------------------------------------------------------
// Bus device simulator (admin only).
// Lets the project run end-to-end without ESP32 hardware. Each call goes
// through EXACTLY the same server logic as the real device endpoints
// (handleCardScan / processTelemetry); only the event source is marked
// "simulator". The real deviceScan / deviceTelemetry endpoints are
// unchanged and remain ready for a physical device.
// ---------------------------------------------------------------------------

/**
 * Loads the active device bound to a bus.
 *
 * @param {FirebaseFirestore.Firestore} db Firestore instance.
 * @param {*} busId Raw bus ID.
 * @return {Promise<Object>} {id, ref, data}.
 */
async function loadBusDevice(db, busId) {
  if (typeof busId !== "string" || !busId.trim() || busId.includes("/")) {
    throw new HttpsError("invalid-argument", "A valid bus is required.");
  }

  const snap = await db.collection("devices")
      .where("busId", "==", busId.trim())
      .limit(5)
      .get();
  const doc = snap.docs.find((item) => item.data().status === "active");

  if (!doc) {
    throw new HttpsError(
        "failed-precondition",
        "This bus has no active device.",
    );
  }

  return {id: doc.id, ref: doc.ref, data: doc.data()};
}

/**
 * Simulates a bracelet tap on the bus device.
 * Input: {busId, studentId} or {busId, unknown: true}
 */
exports.simulateScan = onCall(async (request) => {
  const db = getFirestore();
  await requireAdminCaller(db, request);
  const data = request.data || {};
  const device = await loadBusDevice(db, data.busId);

  let card = null;
  let uidMasked = "****SIM0";

  if (data.unknown !== true) {
    const studentId = typeof data.studentId === "string" ?
      data.studentId.trim() : "";
    if (!studentId || studentId.includes("/")) {
      throw new HttpsError("invalid-argument", "A valid student is required.");
    }
    const studentDoc = await db.collection("students").doc(studentId).get();
    if (!studentDoc.exists) {
      throw new HttpsError("not-found", "The student was not found.");
    }
    card = {status: "assigned", studentId};
    uidMasked = "****SIM" + studentId.slice(-1).toUpperCase();
  }

  const result = await handleCardScan(db, device, {
    card,
    uidMasked,
    scannedAt: Timestamp.now(),
    source: "simulator",
  });

  return {success: true, result, deviceId: device.id};
});

/**
 * Simulates a telemetry report (GPS + health) from the bus device.
 * Input: {busId, lat, lng, gpsFix?: bool, gpsOk?: bool, rfidOk?: bool}
 */
exports.simulateTelemetry = onCall(async (request) => {
  const db = getFirestore();
  await requireAdminCaller(db, request);
  const data = request.data || {};
  const device = await loadBusDevice(db, data.busId);

  const result = await processTelemetry(db, device, {
    lat: data.lat,
    lng: data.lng,
    gpsFix: data.gpsFix !== false,
    gpsOk: data.gpsOk !== false,
    rfidOk: data.rfidOk !== false,
    satellites: data.gpsFix === false ? 0 : 8,
    hdop: 1.2,
    fw: "simulator",
  }, "simulator");

  return {success: true, ...result, deviceId: device.id};
});

// ---------------------------------------------------------------------------
// Schools registry (admin only).
// Older data stores the school only as a name on students/buses/trips; the
// dashboard merges those names with this registry, so nothing is migrated.
// ---------------------------------------------------------------------------

const SCHOOL_STAGES = ["primary", "intermediate", "secondary"];

/**
 * Normalises a school name: trims and collapses inner whitespace.
 *
 * @param {*} value Raw name.
 * @return {string} Normalised name, or "" when invalid.
 */
function normalizeSchoolName(value) {
  return typeof value === "string" ?
    value.trim().replace(/\s+/g, " ") : "";
}

/**
 * Admin registers a new school.
 * Input: {name, stage, district?}. The document ID is derived from the
 * normalised name, so the same school can never be registered twice.
 */
exports.createSchool = onCall(async (request) => {
  const db = getFirestore();
  const adminUid = await requireAdminCaller(db, request);
  const data = request.data || {};

  const name = normalizeSchoolName(data.name);
  const stage = typeof data.stage === "string" ? data.stage : "";
  const district = typeof data.district === "string" ?
    data.district.trim().replace(/\s+/g, " ") : "";

  if (
    name.length < 3 ||
    name.length > 120 ||
    !SCHOOL_STAGES.includes(stage) ||
    district.length > 100
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Enter a valid school name, stage, and district.",
    );
  }

  const schoolId = "school_" + createHash("sha256")
      .update(name)
      .digest("hex")
      .slice(0, 20);
  const schoolRef = db.collection("schools").doc(schoolId);
  const now = FieldValue.serverTimestamp();
  const batch = db.batch();

  // create() fails if the document already exists (duplicate name).
  batch.create(schoolRef, {
    name,
    stage,
    district: district || null,
    createdBy: adminUid,
    createdAt: now,
  });
  batch.create(db.collection("audit_logs").doc(), {
    entity: "school",
    action: "school_created",
    actorUid: adminUid,
    schoolId,
    schoolName: name,
    createdAt: now,
  });

  try {
    await batch.commit();
  } catch (error) {
    if (error.code === 6 || error.code === "already-exists") {
      throw new HttpsError(
          "already-exists",
          "A school with this name is already registered.",
      );
    }
    throw error;
  }

  return {success: true, schoolId};
});

/**
 * Admin deletes a registered school. Refused while any student or bus still
 * belongs to it, so no data is ever orphaned.
 * Input: {schoolId}
 */
exports.deleteSchool = onCall(async (request) => {
  const db = getFirestore();
  const adminUid = await requireAdminCaller(db, request);
  const schoolId = (request.data || {}).schoolId;

  if (typeof schoolId !== "string" || !schoolId.trim() ||
      schoolId.length > 128 || schoolId.includes("/")) {
    throw new HttpsError("invalid-argument", "A valid school ID is required.");
  }

  const schoolRef = db.collection("schools").doc(schoolId.trim());
  const schoolDoc = await schoolRef.get();

  if (!schoolDoc.exists) {
    throw new HttpsError("not-found", "The school could not be found.");
  }

  const name = schoolDoc.data().name;
  const [students, buses] = await Promise.all([
    db.collection("students").where("school", "==", name).limit(1).get(),
    db.collection("buses").where("school", "==", name).limit(1).get(),
  ]);

  if (!students.empty || !buses.empty) {
    throw new HttpsError(
        "failed-precondition",
        "This school still has students or buses.",
    );
  }

  const now = FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.delete(schoolRef);
  batch.create(db.collection("audit_logs").doc(), {
    entity: "school",
    action: "school_deleted",
    actorUid: adminUid,
    schoolId: schoolRef.id,
    schoolName: name,
    createdAt: now,
  });
  await batch.commit();

  return {success: true};
});
