# FocusNFlow — Campus Study Organizer

Flutter + Firebase source project aligned to the **FocusNFlow** proposal. This archive contains the app source, Firestore security rules, callable Cloud Functions, a fixed 20-scenario Featured AI Logic dataset, and automated tests. It is a source project: Firebase credentials and generated platform files are intentionally not included.

## Features in this project

- Email/password registration and sign-in.
- User profile with course list and editable weekly availability window.
- Campus room list with minimum-seat, amenity, and available-only filters. Unknown, stale, full, and fresh occupancy are distinguished.
- Study group creation, join by group ID, leave, capacity enforcement in callable functions, member-only chat.
- Group session proposal, accept, revise, and cancel. Creation/revision checks room occupancy/capacity and prevents room or attendee time conflicts server-side.
- Shared focus timer whose state is changed by callable Cloud Functions.
- Local Featured AI Logic heuristic that ranks tasks, schedules time blocks, shows a distinct top-three sequence, reports feasibility and daily workload variance, and displays a deadline-first baseline comparison.
- A committed 20-scenario evaluation dataset in `assets/evaluation/scenarios.json`.

## Important scope and limitations

- The Featured AI Logic is a deterministic, explainable heuristic, **not a trained machine-learning model**. It runs locally and does not send course names, deadlines, or availability to an external AI provider.
- The evaluation test loads all 20 fixed scenarios and measures full-feasibility counts for the heuristic and deadline-first baseline. Run the tests and record actual output; do not claim the heuristic outperforms the baseline unless your measured results show that.
- Weekly availability is currently one daily time window applied to each day of the week. The planner uses that saved window for the next seven days. Tasks are currently entered in the planner screen and held in app state; persistent task CRUD is a remaining enhancement.
- Room data must be populated by a trusted campus/admin process. The app intentionally cannot write occupancy. A room needs `updatedAt` within 15 minutes for session booking to proceed.
- Group discovery is by a group ID/invite code, consistent with the proposal's rule that only members can read group documents. Share the Firestore group document ID with classmates.
- The shared timer is real-time through Firestore, but the group ID is entered manually in the timer tab.
- Remote Config, Analytics, Crashlytics, FCM notifications, and emulator-based security/integration tests are not configured in this archive. Add them if your instructor expects the technical-plan items rather than treating them as scope changes.
- Flutter/Dart were not installed in the generation environment, so this archive has **not** been run through `flutter analyze` or `flutter test`. Run those locally and fix any SDK/platform-specific issues before submission.

## 1. Prerequisites

- Flutter stable with Dart 3.3 or later.
- Node.js 20 or later and npm.
- Firebase CLI: `npm install -g firebase-tools`.
- FlutterFire CLI: `dart pub global activate flutterfire_cli`.

## 2. Create platform folders and configure Firebase

Extract this ZIP, open a terminal in the `FocusNFlow` folder, and run:

```bash
flutter create .
dart pub global activate flutterfire_cli
firebase login
flutterfire configure
```

Select your Firebase project and the platforms you intend to build. `flutterfire configure` generates `lib/firebase_options.dart`, which is imported by `lib/main.dart`. Do not upload your private service-account JSON or signing keys to GitHub.

In the Firebase console:

1. Enable **Authentication → Sign-in method → Email/Password**.
2. Create/enable **Cloud Firestore** in production mode.
3. Deploy the rules and functions below.
4. Add trusted room records as described in the data model.

Then run:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## 3. Deploy Firestore rules and Cloud Functions

From the project root:

```bash
npm --prefix functions install
npm --prefix functions run build
firebase deploy --only firestore:rules,functions
```

Cloud Functions require the Firebase project to be on the Blaze plan where required by current Firebase billing policy. Review the Firebase pricing and configure budget alerts before enabling paid services.

## 4. Firestore data model

### `users/{uid}`

```json
{
  "displayName": "Student Name",
  "email": "student@example.edu",
  "createdAt": "Firestore Timestamp",
  "courses": ["CSC 4360", "MATH 2211"],
  "availability": [
    {"day": "Monday", "start": "09:00", "end": "17:00"}
  ]
}
```

The profile UI saves the same time window for each weekday. Users can read and update only their own profile.

### `rooms/{roomId}`

```json
{
  "name": "Library 2A",
  "capacity": 12,
  "currentOccupancy": 4,
  "amenities": ["Whiteboard", "Power outlets"],
  "updatedAt": "Firestore Timestamp"
}
```

Write room documents only from a trusted campus feed or administrator. Occupancy older than 15 minutes is treated as stale and is rejected for booking.

### `groups/{groupId}`

```json
{
  "name": "CSC 4360 Study Group",
  "course": "CSC 4360",
  "owner": "firebase-auth-uid",
  "members": ["firebase-auth-uid"],
  "capacity": 8,
  "createdAt": "Firestore Timestamp"
}
```

The document ID is the invite code. Group membership is changed by `joinStudyGroup` and `leaveStudyGroup` Cloud Functions, not direct client writes.

Subcollections:

- `groups/{groupId}/messages/{messageId}` — member-only chat messages.
- `groups/{groupId}/sessions/{sessionId}` — session proposals and status.
- `groups/{groupId}/timer/current` — shared timer state.
- `studySessions/{sessionId}` — server-side conflict index for scheduled/accepted sessions.

## 5. Featured AI Logic evaluation

The fixed dataset is `assets/evaluation/scenarios.json` (20 cases). It includes overloaded scenarios, invalid/missing estimates, overlapping availability, no availability, and past availability. Run:

```bash
flutter test test/featured_ai_evaluation_test.dart --reporter expanded
```

The test prints the number of fully feasible scenarios for the heuristic and deadline-first baseline. Include the actual output in your report. The code does not claim the heuristic is better; the comparison is empirical.

## 6. Before submitting

- Run `flutter analyze` and `flutter test`; save the output.
- Run on an Android emulator/device and, if required, an iOS simulator/device.
- Test registration, invalid login, profile edits, room filters, stale/unknown occupancy, group capacity, group chat permissions, join/leave, session conflicts, revise/accept/cancel, and shared timer synchronization with at least two accounts.
- Populate campus rooms with trusted occupancy data or explain that the feed is simulated/unavailable.
- Add screenshots and a short demo video if required by your rubric.
- Do not claim Firebase deployment, tests, AI performance, or platform builds that you have not personally verified.

## Project layout

```text
lib/                 Flutter application and screens
lib/services/        Firebase service layer
functions/src/       Callable Cloud Functions
firestore.rules      Firestore security rules
assets/evaluation/   Fixed 20-scenario dataset
test/                Unit, widget, and evaluation tests
```
