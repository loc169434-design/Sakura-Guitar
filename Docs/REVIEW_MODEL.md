# Review Recall Model (`review-model.json`)

## Method

`Sakura Guitar/Resources/review-model.json` predicts the probability `P(correct | ReviewFeatures, userBias)` for spaced-repetition warm-up items across four question kinds (`tabToFret`, `noteName`, `chordName`, `strumPattern`).

### 1. Synthetic Learner Simulator (`Tools/review/simulate.py`)

Because real user review logs are not yet collected, training and evaluation use a seeded simulator (`seed=2026`, `n_learners=800`, split strictly by learner: 600 train / 200 unseen test):

- **Latent learner & skill ability**: global ability `theta_global ~ N(0.30, 1.50)` plus per-skill offsets `N(0, 0.45)` across 8 guitar skills.
- **Spaced-repetition forgetting curves**: item half-life starts per-learner (`0.8..16.0` days) and grows with successful reviews `half_life * (1 + 0.90 * successes)`; retrieval decays as `base_strength * 0.5^(days / half_life)`.
- **Kind-specific guessing**: `tabToFret` uses fretboard guessing `0.05`; 4-option questions (`noteName`, `chordName`, `strumPattern`) use `0.25`.
- **Slips, fatigue, irregular gaps & skips**: per-learner slip + within-session fatigue (`0.008 * trial_idx`), irregular inter-session day gaps (short 1–10d + occasional 3–65d absences), and ~3.5% random skips.
- **Injected noise with ground-truth tags**: `button_masher` learners (~7%, fast 160–460 ms & chance-level accuracy), `afk` learners (~5%, 16–95 s response times), `malformed` rows (`responseMs < 150` or `> 60000`, future timestamps, unknown kinds), `duplicate` events, `clock_skew` (timestamp/day mismatches and backward `attemptIndex` order), and 2% `label_noise`.
- Output matches interface-7 JSONL (`v, ts, day, item, skill, kind, correct, responseMs, attemptIndex, skipped`) plus `learner`, `learnerType`, and `truthTag`.

### 2. Multi-Layer Data Filter (`Tools/review/filters.py`)

Before feature fitting or training, raw events pass through four sequential layers:

| Layer | Rule | Input | Kept | Removed | Breakdown / Notes |
| --- | --- | ---: | ---: | ---: | --- |
| **L1** | Schema & range | 59,163 | 55,956 | 3,207 | `skipped`: 1,936; `responseMs` `<150` or `>60000`: 820; `future_timestamp`: 234; `unknown_kind`: 217 |
| **L2** | Dedupe & session integrity | 55,956 | 54,000 | 1,956 | `duplicate_attempt`: 826; `attempt_order_skew`: 536; `ts_day_mismatch`: 397; `duplicate_near_ts`: 197 |
| **L3** | Learner anomaly (robust MAD z) | 54,000 | 48,205 | 5,795 | Flagged 67 / 600 learners (36 `button_masher`, 31 `afk`) |
| **L4** | OOF label-noise (`p_obs < 0.05`, cap 5%) | 48,205 | 48,203 | 2 | 2 rows below 0.05 (cap 2,410) |

**L3 Learner-Level Detection vs. Ground Truth (Train, 600 learners):**
- **Precision**: `0.9701` (`TP=65, FP=2`)
- **Recall**: `1.0000` (`FN=0`)
- **F1**: `0.9848`

### 3. Causal Features, Regularization & 1-SE Model Selection (`Tools/review/train.py`)

Features at event `t` use strictly prior observations (`attempts >= 1` review trials; `n=42,306` train, `n=13,540` clean unseen test):
1. `mastery` (prior BKT `SkillTracker` estimate matching `Core/SkillTracker.swift`)
2. `log1pDays` (`log(1 + daysSinceSeen)`)
3. `log1pAttempts` (`log(1 + attempts)`)
4. `recentAccuracy` (rolling accuracy on prior item/skill attempts)
5. `responseTimeZ` (`(log(1 + medianResponseMs) - rtLogMean) / rtLogStd` over prior valid attempts, fit on train only)
6–9. One-hot `kind`: `tabToFret`, `noteName`, `chordName`, `strumPattern`
10. `masteryXLogDays` (`mastery * log1pDays`)

Every engineered feature is clamped to its training `[min, max]` range and standardized (`StandardScaler` fit on train only). Model selection runs `GroupKFold(n_splits=5)` grouped by `learner` (zero learner overlap across folds), sweeping `LogisticRegression` (`C` in `[0.001..30]`) against a 2-layer `MLPClassifier(16, 8)` (`alpha` in `[0.001..10]`):

- **Lowest CV log-loss**: `MLP(16x8, alpha=0.1)` with `0.56608` (`SE = 0.00437`, 1-SE threshold `<= 0.57045`).
- **1-SE selection toward simpler model**: **`LogReg(C=0.003)`** (`CV logLoss = 0.57032 <= 0.57045`), giving a compact linear logit that generalizes cleanly and exports directly to `ReviewModel.swift`.
- At runtime in Swift (`Sakura Guitar/Core/ReviewModel.swift`), `recallProbability(_:userBias:)` adds `userBias` directly to the logit before the logistic sigmoid, and `ReviewModel.bundled()` loads `review-model.json` from `Bundle.main` with automatic fallback to `.heuristic`.

## Evaluation Metrics

| Split / Baseline | n | AUC | Log-Loss | Brier | ECE |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Train (filtered)** | 42,306 | 0.7687 | 0.5698 | 0.1930 | 0.0109 |
| **CV (5-fold GroupKFold)** | 42,306 | 0.7679 | 0.5703 | 0.1932 | 0.0169 |
| **Test (unseen clean learners)** | 13,540 | **0.7836** | **0.5596** | **0.1891** | **0.0259** |
| **Unfiltered train -> Test** | 13,540 | 0.7787 | 0.5652 | 0.1912 | 0.0279 |
| **Swift heuristic -> Test** | 13,540 | 0.7543 | 0.5913 | 0.2029 | 0.0476 |

- **Train − Test AUC gap**: `-0.0149` (`|gap| < 0.02`).
- **Filtering impact on unseen clean learners**: improves test log-loss from `0.5652` to `0.5596`, AUC from `0.7787` to `0.7836`, Brier from `0.1912` to `0.1891`, and ECE from `0.0279` to `0.0259`.
- **Heuristic baseline comparison**: beats the Swift heuristic on test log-loss by `0.0317` (`0.5596` vs `0.5913`) and halves ECE (`0.0259` vs `0.0476`).

## Distribution-Shift Test

Evaluated on an independent shifted cohort (`seed=2127`, `n_learners=300`) with heavier noise (`14%` button-mashers, `10%` AFK, `4%` malformed, `4%` duplicates, `3%` clock skew, `5%` label noise), longer irregular day gaps (`2.0x`), faster forgetting (`0.70x` half-life), harder items (`+0.35`), and higher slip (`0.09`):

- **Shift filter counts**: L1 removed `2,080 / 23,942`, L2 removed `1,606`, L3 flagged `65 / 300` learners (`precision=1.0000, recall=1.0000`), L4 removed `0`.
- **Shift (clean unseen learners, `n=12,857`)**: `AUC=0.7209` (`-0.0627` vs test), `logLoss=0.5987` (`+0.0390`), `Brier=0.2050` (`+0.0158`), `ECE=0.0212` (`-0.0047`).
- **Shift (L1–L3 filtered full cohort, `n=13,531`)**: `AUC=0.6935`, `logLoss=0.6249`, `Brier=0.2161`, `ECE=0.0404`.

## Limitations

- **Synthetic training data**: all parameters are learned from simulated learners; real user forgetting curves, guessing behaviour, and app distraction patterns may differ.
- **Conservative L4 pruning**: because 4-option guessing floors probability at `0.25` and slips occur naturally, OOF probabilities rarely cross `0.95` or `0.05`, so L4 (`p_obs < 0.05`) only removes extreme outliers.
- **Linear feature capacity**: logistic regression captures global decay and mastery interaction (`mastery × log1pDays`), trading ~0.004 CV log-loss vs. an MLP for calibration stability, interpretability, and zero-dependency Swift inference.
- **Per-user adaptation**: `updatedBias` applies a simple bounded online step (`±0.05 * residual`) rather than hierarchical Bayesian per-learner half-life estimation.

## Retraining from Exported JSONL

The app writes local review events to `Application Support/SakuraGuitar/review-events.jsonl` (interface-7 schema). To inspect filtering on an exported log or retrain by merging real events (weighted `3x` relative to simulated rows):

```sh
Tools/.venv/bin/python Tools/review/filters.py --input path/to/review-events.jsonl
Tools/.venv/bin/python Tools/review/train.py --real path/to/review-events.jsonl
./Tools/run_checks.sh
```
