# Review Recall Model (`review-model.json`)

## Method

`Sakura Guitar/Resources/review-model.json` (synced to `android/app/src/main/assets/review-model.json`) predicts the recall probability `P(correct | ReviewFeatures, userBias)` for spaced-repetition warm-up items across four prompt kinds (`tabToFret`, `noteName`, `chordName`, `strumPattern`).

### 1. Expanded Curriculum Learner Simulator (`Tools/review/simulate.py`)

Training and evaluation simulate **`2,400` heterogeneous learners** (`seed=2026`, `reference_day=150`, split strictly by learner: **`1,800` train learners / `600` unseen test learners**, zero learner overlap) across the expanded **62-lesson / 29-song / 15-drill** `guitar-curriculum.json` mapped to the 8-skill review domain (`openStrings`, `fretNotes`, `tabReading`, `sheetReading`, `openChords`, `rhythm`, `melody`, `strumming`):

- **Latent learner & skill ability**: global ability `theta_global ~ N(0.28, 1.45)` plus per-skill offsets `N(0, 0.45)` and stage-gated curriculum progression (`stages 1..12`).
- **Spaced-repetition forgetting curves**: per-learner initial half-life (`0.8..18.0` days) growing with successful reviews `half_life * (1 + 0.88 * successes)`; retrieval decays as `base_strength * 0.5^(days / half_life)`.
- **Weekend cadence & Tết holiday breaks**: mixes daily/weekday learners, weekend-cluster learners (`1d` Sat–Sun gap + `5–6d` weekday gap), and **7–18 day Tết / vacation breaks** (~32% of learners) alongside exponential/log-normal absences.
- **Kind-specific guessing & slips**: `tabToFret` uses fretboard baseline `0.05` and 4-option MCQs (`noteName`, `chordName`, `strumPattern`) use `0.25` (with per-learner guessing variation), combined with per-learner slip + within-session fatigue (`0.007 * trial_idx`) and ~3.2% skips.
- **Injected noise with ground-truth tags**: `button_masher` learners (~7%), `afk` learners (~5%), intra-session mechanical `rapid_burst` sequences (~7% of clean sessions, 3–4 trials `< 315 ms` with low cadence variance), `malformed` rows (`< 150 ms`, `> 60,000 ms`, future timestamps, unknown kinds), `duplicate` events, `clock_skew` (`ts`/`day` mismatch & backward `attemptIndex`), and 1.5% `label_noise`.

### 2. Multi-Layer Data-Hygiene Filter (`Tools/review/filters.py`)

Before feature scaling or model fitting, raw training events pass through four sequential hygiene layers:

| Layer | Rule | Input | Kept | Removed | Breakdown / Notes |
| --- | --- | ---: | ---: | ---: | --- |
| **L1** | Schema, NULL/NaN & range | 204,477 | 193,293 | 11,184 | `skipped`: 6,494; `response_ms_out_of_range`: 3,176; `unknown_kind`: 762; `future_timestamp`: 752 |
| **L2** | Dedupe, session integrity & rapid-guess bursts | 193,293 | 180,949 | 12,344 | `rapid_guess_burst`: 5,626; `duplicate_attempt`: 2,842; `attempt_order_skew`: 1,646; `ts_day_mismatch`: 1,344; `duplicate_near_ts`: 886 |
| **L3** | Learner anomaly & monotone consistency (MAD z) | 180,949 | 160,194 | 20,755 | Flagged 244 / 1,800 learners (133 `button_masher`, 111 `afk`) |
| **L4** | Learner-stratified `GroupKFold(5)` OOF label noise | 160,194 | 160,178 | 16 | `p_obs < 0.07` (cap 4,805), **0 learner leakage across folds** |

**L3 Learner-Level Detection vs. Ground Truth (Train, 1,800 learners):**
- **Precision**: `0.9631` (`TP=235, FP=9`)
- **Recall**: `1.0000` (`FN=0`)
- **F1**: `0.9812`

### 3. Causal Features, Anti-Overfitting CV & Probability Calibration (`Tools/review/train.py`)

Features at event `t` use strictly prior observations (`attempts >= 1` review trials; `n=140,062` train, `n=46,507` clean unseen test across 600 held-out learners):
1. `mastery` (prior BKT `SkillTracker` estimate matching `Core/SkillTracker.swift` & `AiProgressionModels.kt`)
2. `log1pDays` (`log(1 + daysSinceSeen)`)
3. `log1pAttempts` (`log(1 + attempts)`)
4. `recentAccuracy` (rolling accuracy on prior item/skill attempts)
5. `responseTimeZ` (`(log(1 + medianResponseMs) - rtLogMean) / rtLogStd`, fit on training split only)
6–9. One-hot `kind`: `tabToFret`, `noteName`, `chordName`, `strumPattern`
10. `masteryXLogDays` (`mastery * log1pDays`)

Every engineered feature is clamped to its training `[clampMin, clampMax]` envelope and standardized (`StandardScaler` fit strictly on training folds). Model selection runs learner-stratified `StratifiedGroupKFold(n_splits=5)` (asserting zero learner overlap in every fold), comparing L2 `LogisticRegression` (`C` in `[0.001..30]`) against regularized `MLPClassifier(16, 8, early_stopping=True)` (`alpha` in `[0.001..10]`):

- **Best nonlinear benchmark**: `MLP(16x8, alpha=0.1)` (`CV logLoss = 0.57132, SE = 0.00066, CV AUC = 0.7672, CV ECE = 0.0097`).
- **Exported cross-platform linear model**: **`LogReg(C=1.0) + Out-of-Fold Platt Calibration`** (`slope = 0.9997, intercept = -0.0003` folded directly into `(weights, bias)`), guaranteeing 100% runtime schema parity with `ReviewModel.swift` and `AiProgressionModels.kt` while keeping `ECE < 0.015`.

## Evaluation Metrics

| Split / Baseline | n | ROC-AUC | F1 | Log-Loss | Brier | ECE |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **Train (L1–L4 filtered, 1,800 learners)** | 140,062 | 0.7597 | 0.7399 | 0.5793 | 0.1972 | 0.0108 |
| **CV (5-fold learner-disjoint GroupKFold)** | 140,062 | 0.7596 | 0.7400 | 0.5794 | 0.1973 | 0.0116 |
| **Test (600 unseen clean learners)** | 46,507 | **0.7651** | **0.7473** | **0.5726** | **0.1946** | **0.0132** |
| **Unfiltered train -> Test** | 46,507 | 0.7597 | 0.7329 | 0.5813 | 0.1982 | 0.0394 |
| **Heuristic baseline -> Test** | 46,507 | 0.7485 | 0.6698 | 0.6012 | 0.2075 | 0.0729 |

- **Zero overfitting**: Train − Test AUC gap is **`-0.0054`** (`|gap| < 0.006`), with **0 shared learners** between train and test.
- **Probability calibration**: Held-out `ECE = 0.0132` (`< 0.025` target), **3.0x better calibrated** than unfiltered training (`0.0394`) and **5.5x better calibrated** than the heuristic (`0.0729`).
- **Monotonicity & parity checks**: Verified strict monotonic forgetting decay across `[0, 1, 3, 7, 14, 30, 60]` days for all 4 question kinds and `< 1e-6` JSON parity across 5 golden check vectors on both iOS and Android.

## Distribution-Shift Test

Evaluated on an independent shifted cohort (`seed=2127`, `n_learners=600`) with heavier noise (`14%` button-mashers, `10%` AFK, `14%` rapid-burst sessions, `4%` malformed, `4%` duplicates, `3%` clock skew, `4.5%` label noise), 55% Tết break incidence, longer gaps (`1.9x`), faster forgetting (`0.72x` half-life), harder items (`+0.32`), and higher slip (`0.085`):

- **Shift (clean unseen learners, `n=34,686`)**: `AUC = 0.7214`, `Log-Loss = 0.6027`, `Brier = 0.2068`, **`ECE = 0.0179`** (`< 0.025` calibration preserved under shift).

## Retraining & Asset Sync CLI

```sh
Tools/.venv/bin/python Tools/review/simulate.py --n-learners 2400 --seed 2026 --out Tools/review/sim-events.jsonl
Tools/.venv/bin/python Tools/review/filters.py --input Tools/review/sim-events.jsonl
Tools/.venv/bin/python Tools/review/train.py --n-learners 2400 --seed 2026 --out "Sakura Guitar/Resources/review-model.json"
# Optional: merge exported real user JSONL (weighted 3x)
Tools/.venv/bin/python Tools/review/train.py --n-learners 2400 --seed 2026 --real path/to/review-events.jsonl
Tools/.venv/bin/python Tools/sync_android_assets.py
./Tools/run_checks.sh
```
