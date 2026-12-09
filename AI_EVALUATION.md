# Featured AI Logic — evaluation record

## Contract from the project proposal

Input: courses, deadlines, estimated task hours, and weekly availability. Output: a ranked study sequence of three tasks with suggested time blocks. Baseline: deadline-first sorting. Metrics: feasibility rate and workload balance (variance of daily hours). Failure case: insufficient availability must produce unscheduled tasks and a deadline-first fallback. Privacy: task and availability data remain in the app's own Firebase/local workflow; this implementation does not call an external AI service.

## Implementation

`StudyPlannerEngine` is a deterministic heuristic using time-to-deadline, difficulty, and estimated duration. It normalizes overlapping availability intervals, avoids fabricated placeholder blocks, returns unscheduled tasks, and exposes a deadline-first baseline mode. The planner screen displays the top three distinct tasks, the full schedule, heuristic feasibility, baseline feasibility, and daily workload variance.

This is a rule-based Featured AI Logic module, not a trained model or LLM. Difficulty is a user-entered heuristic factor and is not a validated measure of cognitive effort.

## Fixed dataset

`assets/evaluation/scenarios.json` contains 20 fixed scenarios with stable IDs and timestamps. Cases cover typical workload, overloaded weeks, overlapping availability, no availability, short deadlines, missing estimates, and past availability.

Run:

```bash
flutter test test/featured_ai_evaluation_test.dart --reporter expanded
```

The test prints how many scenarios are fully feasible for each ordering. Record the actual test output in the final report. Do not invent or assume a performance advantage.

## Metric definitions

- Feasibility rate: fully scheduled valid tasks divided by valid tasks.
- Workload balance: variance of daily scheduled hours. Lower variance can indicate more even scheduling, but zero can also mean no work was scheduled.
- Unscheduled tasks: tasks that could not be completely placed before their deadlines, plus invalid inputs.

The test uses the same availability slots and allocation algorithm for both task orderings, so the comparison isolates ordering. If you change the heuristic or dataset, rerun both methods against the same unchanged scenario set and document the change.

## Known limitation

Weekly availability currently supports one start/end window applied to all seven days, and task entries are held locally in the planner screen rather than persisted. A full production version should support separate weekday windows, task persistence, and reproducible exported metric reports.
