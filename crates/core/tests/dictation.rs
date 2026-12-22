use expect_test::{Expect, expect};
use undertone_core::dictation::{Dictation, Event, Failure, Moment, Route, TakeId};

fn check(script: &[(u64, Event)], expected: &Expect) {
    let mut dictation = Dictation::starting_at(TakeId(1));
    let mut printed = String::new();
    for (milliseconds, event) in script {
        printed += &format!("{milliseconds} {event:?}\n");
        let now = Moment {
            milliseconds: *milliseconds,
        };
        for effect in dictation.handle(event.clone(), now) {
            printed += &format!("    {effect:?}\n");
        }
    }
    expected.assert_eq(&printed);
}

fn finished(take: u64) -> Event {
    Event::RecorderFinished {
        take: TakeId(take),
        heard_speech: true,
    }
}

fn text(take: u64, text: &str) -> Event {
    answer(take, Route::Primary, text)
}

fn answer(take: u64, route: Route, text: &str) -> Event {
    Event::Transcribed {
        take: TakeId(take),
        route,
        text: text.to_owned(),
    }
}

fn failed(take: u64, route: Route, failure: Failure) -> Event {
    Event::TranscriptionFailed {
        take: TakeId(take),
        route,
        failure,
    }
}

#[test]
fn holding_records_until_release() {
    check(
        &[
            (0, Event::HoldPressed),
            (90, Event::RecorderReady { take: TakeId(1) }),
            (150, Event::HoldSettled { take: TakeId(1) }),
            (2_000, Event::HoldReleased),
            (2_010, finished(1)),
            (3_500, text(1, " Hello. ")),
        ],
        &expect![[r#"
            0 HoldPressed
                StartRecorder { take: TakeId(1) }
                AwaitSettledHold { take: TakeId(1) }
                Show(Holding)
            90 RecorderReady { take: TakeId(1) }
            150 HoldSettled { take: TakeId(1) }
                Play(Start)
            2000 HoldReleased
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            2010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            3500 Transcribed { take: TakeId(1), route: Primary, text: " Hello. " }
                Paste { take: TakeId(1), text: "Hello." }
                Conclude { take: TakeId(1), verdict: Transcribed { route: Primary, text: "Hello." } }
                Show(Hidden)
                Play(Finish)
        "#]],
    );
}

#[test]
fn quick_tap_keeps_recording_until_the_next_press() {
    check(
        &[
            (0, Event::HoldPressed),
            (150, Event::HoldReleased),
            (4_000, Event::HoldPressed),
            (4_100, Event::HoldReleased),
        ],
        &expect![[r#"
            0 HoldPressed
                StartRecorder { take: TakeId(1) }
                AwaitSettledHold { take: TakeId(1) }
                Show(Holding)
            150 HoldReleased
                Show(Listening { trigger: Hold })
            4000 HoldPressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            4100 HoldReleased
        "#]],
    );
}

#[test]
fn toggle_starts_and_stops() {
    check(
        &[
            (0, Event::TogglePressed),
            (90, Event::RecorderReady { take: TakeId(1) }),
            (900, Event::TogglePressed),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            90 RecorderReady { take: TakeId(1) }
                Play(Start)
            900 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
        "#]],
    );
}

#[test]
fn using_the_hold_key_in_a_shortcut_drops_the_recording() {
    check(
        &[
            (0, Event::HoldPressed),
            (120, Event::HoldCombined),
            (200, Event::HoldReleased),
        ],
        &expect![[r#"
            0 HoldPressed
                StartRecorder { take: TakeId(1) }
                AwaitSettledHold { take: TakeId(1) }
                Show(Holding)
            120 HoldCombined
                DiscardRecorder { take: TakeId(1) }
                Show(Hidden)
            200 HoldReleased
        "#]],
    );
}

#[test]
fn escape_discards_a_short_recording() {
    check(
        &[(0, Event::TogglePressed), (3_000, Event::EscapePressed)],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            3000 EscapePressed
                DiscardRecorder { take: TakeId(1) }
                Show(Hidden)
        "#]],
    );
}

#[test]
fn escape_confirms_before_discarding_a_long_recording() {
    check(
        &[
            (0, Event::TogglePressed),
            (30_000, Event::EscapePressed),
            (31_000, Event::EscapePressed),
            (32_000, Event::EscapePressed),
            (33_000, Event::ReturnPressed),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            30000 EscapePressed
                Show(ConfirmingDiscard)
            31000 EscapePressed
                Show(Listening { trigger: Toggle })
            32000 EscapePressed
                Show(ConfirmingDiscard)
            33000 ReturnPressed
                DiscardRecorder { take: TakeId(1) }
                Show(Hidden)
        "#]],
    );
}

#[test]
fn text_is_pasted_in_the_order_it_was_spoken() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (1_500, Event::TogglePressed),
            (2_500, Event::TogglePressed),
            (2_510, finished(2)),
            (3_000, text(2, "Second.")),
            (4_000, text(1, "First.")),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            1500 TogglePressed
                StartRecorder { take: TakeId(2) }
                Show(Listening { trigger: Toggle })
            2500 TogglePressed
                FinishRecorder { take: TakeId(2) }
                Show(Processing { backup: false })
                Play(Stop)
            2510 RecorderFinished { take: TakeId(2), heard_speech: true }
                Transcribe { take: TakeId(2), route: Primary }
            3000 Transcribed { take: TakeId(2), route: Primary, text: "Second." }
                Conclude { take: TakeId(2), verdict: Transcribed { route: Primary, text: "Second." } }
            4000 Transcribed { take: TakeId(1), route: Primary, text: "First." }
                Paste { take: TakeId(1), text: "First." }
                Paste { take: TakeId(2), text: "Second." }
                Conclude { take: TakeId(1), verdict: Transcribed { route: Primary, text: "First." } }
                Show(Hidden)
                Play(Finish)
        "#]],
    );
}

#[test]
fn a_failure_falls_back_then_offers_retry() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (2_000, failed(1, Route::Primary, Failure::TimedOut)),
            (3_000, failed(1, Route::Fallback, Failure::Unreachable)),
            (4_000, Event::RetryClicked),
            (5_000, text(1, "Recovered.")),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            2000 TranscriptionFailed { take: TakeId(1), route: Primary, failure: TimedOut }
                Transcribe { take: TakeId(1), route: Fallback }
                Show(Processing { backup: true })
            3000 TranscriptionFailed { take: TakeId(1), route: Fallback, failure: Unreachable }
                Conclude { take: TakeId(1), verdict: Failed }
                Show(Failed { failure: TimedOut, can_retry: true })
                Play(Failure)
            4000 RetryClicked
                Transcribe { take: TakeId(1), route: Primary }
                Show(Processing { backup: false })
            5000 Transcribed { take: TakeId(1), route: Primary, text: "Recovered." }
                Paste { take: TakeId(1), text: "Recovered." }
                Conclude { take: TakeId(1), verdict: Transcribed { route: Primary, text: "Recovered." } }
                Show(Hidden)
                Play(Finish)
        "#]],
    );
}

#[test]
fn escape_cancels_processing_and_ignores_late_text() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (1_500, Event::EscapePressed),
            (2_000, text(1, "Too late.")),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            1500 EscapePressed
                CancelTranscription { take: TakeId(1) }
                Conclude { take: TakeId(1), verdict: Cancelled }
                Show(Hidden)
            2000 Transcribed { take: TakeId(1), route: Primary, text: "Too late." }
        "#]],
    );
}

#[test]
fn silence_says_so_and_closes() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (
                1_010,
                Event::RecorderFinished {
                    take: TakeId(1),
                    heard_speech: false,
                },
            ),
            (2_500, Event::NoticeExpired),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: false }
                Show(NothingHeard)
                Play(Nothing)
            2500 NoticeExpired
                Show(Hidden)
        "#]],
    );
}

#[test]
fn losing_the_microphone_cannot_be_retried() {
    check(
        &[
            (0, Event::HoldPressed),
            (50, Event::RecorderFailed { take: TakeId(1) }),
            (400, Event::HoldReleased),
            (500, Event::RetryClicked),
            (600, Event::EscapePressed),
        ],
        &expect![[r#"
            0 HoldPressed
                StartRecorder { take: TakeId(1) }
                AwaitSettledHold { take: TakeId(1) }
                Show(Holding)
            50 RecorderFailed { take: TakeId(1) }
                Show(Failed { failure: MicrophoneUnavailable, can_retry: false })
                Play(Failure)
            400 HoldReleased
            500 RetryClicked
            600 EscapePressed
                Show(Hidden)
        "#]],
    );
}

#[test]
fn a_slow_main_model_races_the_backup_and_the_first_answer_wins() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (6_000, Event::PrimarySlow { take: TakeId(1) }),
            (8_000, answer(1, Route::Fallback, "From the backup.")),
            (9_000, text(1, "Too late.")),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            6000 PrimarySlow { take: TakeId(1) }
                Transcribe { take: TakeId(1), route: Fallback }
                Show(Processing { backup: true })
            8000 Transcribed { take: TakeId(1), route: Fallback, text: "From the backup." }
                CancelTranscription { take: TakeId(1) }
                Paste { take: TakeId(1), text: "From the backup." }
                Conclude { take: TakeId(1), verdict: Transcribed { route: Fallback, text: "From the backup." } }
                Show(Hidden)
                Play(Finish)
            9000 Transcribed { take: TakeId(1), route: Primary, text: "Too late." }
        "#]],
    );
}

#[test]
fn a_failed_backup_leaves_the_slow_main_model_running() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (6_000, Event::PrimarySlow { take: TakeId(1) }),
            (7_000, failed(1, Route::Fallback, Failure::SignedOut)),
            (9_000, text(1, "Slow but here.")),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            6000 PrimarySlow { take: TakeId(1) }
                Transcribe { take: TakeId(1), route: Fallback }
                Show(Processing { backup: true })
            7000 TranscriptionFailed { take: TakeId(1), route: Fallback, failure: SignedOut }
                Show(Processing { backup: false })
            9000 Transcribed { take: TakeId(1), route: Primary, text: "Slow but here." }
                Paste { take: TakeId(1), text: "Slow but here." }
                Conclude { take: TakeId(1), verdict: Transcribed { route: Primary, text: "Slow but here." } }
                Show(Hidden)
                Play(Finish)
        "#]],
    );
}

#[test]
fn the_start_sound_waits_for_a_microphone_that_wakes_slowly() {
    check(
        &[
            (0, Event::HoldPressed),
            (150, Event::HoldSettled { take: TakeId(1) }),
            (650, Event::RecorderReady { take: TakeId(1) }),
            (700, Event::RecorderReady { take: TakeId(1) }),
        ],
        &expect![[r#"
            0 HoldPressed
                StartRecorder { take: TakeId(1) }
                AwaitSettledHold { take: TakeId(1) }
                Show(Holding)
            150 HoldSettled { take: TakeId(1) }
            650 RecorderReady { take: TakeId(1) }
                Play(Start)
            700 RecorderReady { take: TakeId(1) }
        "#]],
    );
}

#[test]
fn escape_cancels_while_the_key_is_still_held() {
    check(
        &[
            (0, Event::HoldPressed),
            (3_000, Event::EscapePressed),
            (3_500, Event::HoldReleased),
        ],
        &expect![[r#"
            0 HoldPressed
                StartRecorder { take: TakeId(1) }
                AwaitSettledHold { take: TakeId(1) }
                Show(Holding)
            3000 EscapePressed
                DiscardRecorder { take: TakeId(1) }
                Show(Hidden)
            3500 HoldReleased
        "#]],
    );
}

#[test]
fn a_late_second_answer_cannot_replace_the_first() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (1_500, Event::TogglePressed),
            (2_500, Event::TogglePressed),
            (2_510, finished(2)),
            (3_000, text(2, "Second.")),
            (3_100, text(2, "Replaced.")),
            (3_200, text(2, "")),
            (4_000, text(1, "First.")),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            1500 TogglePressed
                StartRecorder { take: TakeId(2) }
                Show(Listening { trigger: Toggle })
            2500 TogglePressed
                FinishRecorder { take: TakeId(2) }
                Show(Processing { backup: false })
                Play(Stop)
            2510 RecorderFinished { take: TakeId(2), heard_speech: true }
                Transcribe { take: TakeId(2), route: Primary }
            3000 Transcribed { take: TakeId(2), route: Primary, text: "Second." }
                Conclude { take: TakeId(2), verdict: Transcribed { route: Primary, text: "Second." } }
            3100 Transcribed { take: TakeId(2), route: Primary, text: "Replaced." }
            3200 Transcribed { take: TakeId(2), route: Primary, text: "" }
            4000 Transcribed { take: TakeId(1), route: Primary, text: "First." }
                Paste { take: TakeId(1), text: "First." }
                Paste { take: TakeId(2), text: "Second." }
                Conclude { take: TakeId(1), verdict: Transcribed { route: Primary, text: "First." } }
                Show(Hidden)
                Play(Finish)
        "#]],
    );
}

#[test]
fn escape_cancels_the_slow_dictation_but_pastes_the_finished_one_behind_it() {
    check(
        &[
            (0, Event::TogglePressed),
            (1_000, Event::TogglePressed),
            (1_010, finished(1)),
            (1_500, Event::TogglePressed),
            (2_500, Event::TogglePressed),
            (2_510, finished(2)),
            (3_000, text(2, "Second.")),
            (3_500, Event::EscapePressed),
        ],
        &expect![[r#"
            0 TogglePressed
                StartRecorder { take: TakeId(1) }
                Show(Listening { trigger: Toggle })
            1000 TogglePressed
                FinishRecorder { take: TakeId(1) }
                Show(Processing { backup: false })
                Play(Stop)
            1010 RecorderFinished { take: TakeId(1), heard_speech: true }
                Transcribe { take: TakeId(1), route: Primary }
            1500 TogglePressed
                StartRecorder { take: TakeId(2) }
                Show(Listening { trigger: Toggle })
            2500 TogglePressed
                FinishRecorder { take: TakeId(2) }
                Show(Processing { backup: false })
                Play(Stop)
            2510 RecorderFinished { take: TakeId(2), heard_speech: true }
                Transcribe { take: TakeId(2), route: Primary }
            3000 Transcribed { take: TakeId(2), route: Primary, text: "Second." }
                Conclude { take: TakeId(2), verdict: Transcribed { route: Primary, text: "Second." } }
            3500 EscapePressed
                CancelTranscription { take: TakeId(1) }
                Conclude { take: TakeId(1), verdict: Cancelled }
                Paste { take: TakeId(2), text: "Second." }
                Show(Hidden)
                Play(Finish)
        "#]],
    );
}
