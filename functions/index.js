const { onDocumentCreated, onDocumentWritten } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

exports.onNewPrescriptionCreated = onDocumentCreated("requests/{requestId}", async (event) => {
  const snapshot = event.data;
  if (!snapshot) return;
  const data = snapshot.data();
  if (data.status !== "pending") return;

  await admin.messaging().send({
    topic: "pharmacy_sos_alerts",
    notification: {
      title: "روشتة جديدة مطلوبة الآن",
      body: "مريض يبحث عن دواء قريب منك، افتح التطبيق للرد",
    },
    data: {
      type: "new_prescription",
      requestId: event.params.requestId,
      click_action: "FLUTTER_NOTIFICATION_CLICK",
    },
    android: {
      priority: "high",
      notification: {
        channelId: "roshta_urgent_alerts_v2",
        priority: "max",
        defaultSound: true,
      },
    },
  });
});

exports.onPharmacyResponded = onDocumentWritten("requests/{requestId}/responses/{pharmacyId}", async (event) => {
  if (!event.data?.after?.exists) return;
  const response = event.data.after.data();
  if (!response) return;

  const requestSnapshot = await event.data.after.ref.parent.parent.get();
  if (!requestSnapshot.exists) return;
  const request = requestSnapshot.data();
  const patientId = request.patientId;
  if (!patientId) return;

  const patientSnapshot = await admin.firestore().collection("users").doc(patientId).get();
  if (!patientSnapshot.exists) return;
  const token = patientSnapshot.data()?.fcmToken;
  if (!token) return;

  const pharmacyName = response.pharmacyName || "صيدلية";
  await admin.messaging().send({
    token,
    notification: {
      title: "صيدلية ردت على روشتتك!",
      body: `${pharmacyName} ردت على طلبك، اضغط لعرض التفاصيل والموقع`,
    },
    data: {
      type: "pharmacy_response",
      requestId: event.params.requestId,
      pharmacyId: event.params.pharmacyId,
      click_action: "FLUTTER_NOTIFICATION_CLICK",
    },
    android: {
      priority: "high",
      notification: {
        channelId: "roshta_urgent_alerts_v2",
        priority: "max",
        defaultSound: true,
      },
    },
  });
});
