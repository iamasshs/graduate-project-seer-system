# SEER – Smart School Bus Safety & Tracking System

SEER (سَير) is a graduation project that makes the daily school bus trip safer and more transparent for schools, drivers, and parents. Every student wears an RFID wristband that is scanned when boarding and leaving the bus, and the system tracks each bus live on a map. A trip can only be closed when **every student who boarded has also left the bus**, so no child is ever forgotten inside.

## Key Features

- **Safety rule (boarded = alighted):** a trip cannot be completed while the counts differ. A mismatch raises a critical alert to the school administration.
- **RFID boarding and alighting:** wristband scans are processed on the server. Duplicate scans are ignored, and unknown wristbands raise an alert.
- **Live bus tracking:** GPS location every 10 seconds, shown to the admin and to parents (only during an active trip).
- **Parent notifications:** trip start, boarding, delays, arrival, and alighting, with gender-aware Arabic messages.
- **Absence reporting:** parents can report a child's absence for today before the trip starts.
- **First-time riders:** drivers can register a student without a wristband for one trip, still counted by the safety rule.
- **Device simulator:** the full system runs without hardware, through the same server logic used by the real device.
- **SEER AI assistants:** an AI helper for each role, designed with strict privacy (no personal data is sent to the model).
- **Audit log:** every sensitive administrative action is recorded automatically.

## Applications

| Application | Platform | Main users |
|---|---|---|
| Driver app | Flutter (Android / Web) | Bus drivers |
| Parent app | Flutter (Android / Web) | Parents |
| Admin dashboard | Flutter Web | School transport supervisors |
| Bus device | ESP32 + RFID reader + GPS (or the built-in simulator) | Installed on each bus |

All apps share a single unified login screen. The user's role decides which interface opens.

## Tech Stack

- **Frontend:** Flutter (Arabic, RTL)
- **Backend:** Firebase Cloud Functions (Node.js, 2nd Gen)
- **Database:** Cloud Firestore with strict security rules
- **Authentication:** Firebase Authentication
- **Maps:** OpenStreetMap (`flutter_map`)
- **AI:** generative AI model accessed only from Cloud Functions

## Repository Structure

```
app/            Flutter application (driver, parent, admin, shared auth screens)
functions/      Cloud Functions: trips, RFID, devices, alerts, notifications, AI
seer-backend/   Secondary functions codebase (health check)
hardware/       ESP32 bus device firmware
admin-tools/    Helper script for creating the first admin profile
firebase.json   Firebase configuration
```



## Getting Started

**Prerequisites:** Flutter SDK, Node.js, Firebase CLI, and access to the project's Firebase account.

```bash
# Run the app (web)
cd app
flutter pub get
flutter run -d chrome

# Check code quality
flutter analyze
npm --prefix functions run lint
```

Deploy Cloud Functions **one function at a time**, never all at once:

```bash
firebase deploy --only functions:default:FUNCTION_NAME
```

## Security Highlights

- Apps never write trip counts, scan events, or alerts. All of these are written by Cloud Functions only.
- Bus devices authenticate with a per-device key and never write to Firestore directly.
- Wristband IDs are stored only as salted hashes, and the salt is kept in Secret Manager.
- Parents can only see their own children, and drivers only their assigned bus.
- No API keys, device keys, or passwords are stored in this repository.

## Team

| Member | GitHub | Contribution |
|---|---|---|
| **Abdulbaset Saleh** | [@iamasshs](https://github.com/iamasshs) | Driver app, AI integration across all sections, and the Firebase backend (Cloud Functions, Firestore, security) |
| **Hamad Hadi** | [@vvssc9-rgb](https://github.com/vvssc9-rgb) | Web admin dashboard |
| **Ali Al-Harthi** | [@i3cybr](https://github.com/i3cybr) | Parent app and Firebase Authintication|

---

*SEER Smart School Bus System – Graduation Project, 2026.*
