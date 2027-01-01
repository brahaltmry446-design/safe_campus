# Duplicate campus reports (Salamtak)

Based on repository commit `a482916`. This is an additive database migration
and a backend + Flutter feature. It does not rewrite or delete historical reports.

## Behaviour

- Ordinary low/medium-risk reports may be attached to a primary incident if they
  describe the same issue in the same specific campus location, use the same
  category and risk level, have GPS coordinates within 40 m, and the primary
  report was submitted within the past 24 hours and is Pending or In Progress.
- Room/floor formatting, common ordinal floors, Arabic numerals and punctuation
  are normalized for new submissions. An old report without a lookup key can
  still match if its recorded location and category are identical.
- Ambiguous matches, unclear locations, generic descriptions, missing GPS,
  different equipment numbers, elevated risk, SOS/emergency categories, explicit
  repeat reports, and problems already awaiting inspection/closed are not
  automatically linked. No automatic historical cleanup takes place.
- A single exact, unambiguous text match is supported locally. Optional Gemini
  semantic matching compares paraphrases after the independent location,
  time, risk and text checks. Network/model errors fall back to creating a
  separate report. The model's confidence threshold is an output heuristic,
  not a measured probability of correctness.
- Every submission has its own ReportID, student, original description, photos,
  status history and notifications. The supervisor gets one incident card with
  a submission count, linked submissions and their evidence, plus the ability to
  separate any mistaken match. Separation resets that submission to Pending
  while preserving its evidence and history. Linked records are excluded from
  the supervisor's incident counts and assignment/report-generation workflow.
- Status updates propagate transactionally to linked submissions. A hashed
  lock row serializes competing submissions in the same location/category/risk
  scope; conflicting transactions retry. Root status and link updates also
  touch the same root row to avoid a concurrent closure missing a child.
- Only the primary reporter may rate the repair (one rating per verified task,
  as in the existing workflow). Linked reporters can still track progress and
  submit a new report if the issue recurs.

## Optional AI configuration

The API uses the existing Gemini backend configuration, not a new account.
To enable semantic matching, add the following to the **local backend .env**
(without changing the existing database, JWT, Cloudinary, Gemini or push keys):

```dotenv
DUPLICATE_AI_ENABLED=true
```

`GEMINI_API_KEY` must already be available. The optional
`GEMINI_DUPLICATE_MODEL` overrides the existing Gemini model configuration.
When not configured, only an unambiguous exact match is used.

When AI is enabled, limited report descriptions are sent to Gemini for comparison.
The app's appended phone/location metadata, email addresses and long digit
sequences are removed, and student IDs/names from structured records, GPS,
photos and database IDs are not transmitted. Free text may itself contain
identifying information: enable external processing only with appropriate
project/team authorization and privacy arrangements. The service does not log
prompts, responses or keys. Photos are retained for supervisor review, not
compared by the model.

## Deployment / tests

Stop the local Node server before regenerating Prisma. From the project's
`safe-campus-backend` directory:

```powershell
.\node_modules\.bin\prisma.cmd validate
.\node_modules\.bin\prisma.cmd generate
node --test
.\node_modules\.bin\prisma.cmd migrate status
```

Migration status should show only the new `20261231063500_duplicate_report_groups`
migration pending (unless a teammate has already applied it). Coordinate with
the team and back up the shared database before applying it once:

```powershell
.\node_modules\.bin\prisma.cmd migrate deploy
.\node_modules\.bin\prisma.cmd migrate status
```

Never reset the shared database. If migration history has diverged, stop and
review it before deploying. No npm dependency changes are required.

From the Flutter project root:

```powershell
flutter test test/salamtak_duplicate_reports_test.dart
flutter test
flutter build web --release
```

Restart the backend as usual. Test with two student accounts reporting the
same low/medium-risk issue using the exact same building, floor and room from
nearby GPS locations (e.g. "تسرب مياه من سقف المختبر قرب الباب" and "يوجد
تسريب ماء من سقف المختبر قرب الباب", room 300). For a deterministic first
test, use exactly the same description and different students. For a semantic
test, enable Gemini and vary the wording. The supervisor should see one card
with two submissions, with the separate button restoring the second as a
pending report. A different room, emergency or new incident after closure
must remain independent.

Local automated backend tests use in-memory fixtures and simulated Gemini
responses; live Gemini, PostgreSQL migration execution, and Flutter widget
tests require the team development environment.
