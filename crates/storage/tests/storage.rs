use std::fs;

use undertone_core::dictation::TakeId;
use undertone_core::vocabulary::Entry;
use undertone_storage::{Claim, Dictated, History, Outcome, Settings, SettingsFile};

const DAY: u64 = 24 * 60 * 60 * 1_000;

fn dictated(take: u64, recorded_at_milliseconds: u64) -> Dictated {
    Dictated {
        take,
        recorded_at_milliseconds,
        length_milliseconds: 1_000,
        outcome: Outcome::Unfinished,
        text: None,
        model: None,
        app: None,
    }
}

#[test]
fn settings_survive_a_restart() {
    let folder = tempfile::tempdir().unwrap();
    let file = SettingsFile::inside(folder.path()).unwrap();
    assert_eq!(file.load().unwrap(), Settings::default());
    let changed = Settings {
        fallback: None,
        vocabulary: vec![Entry::Word("Undertone".to_owned())],
        ..Settings::default()
    };
    file.save(&changed).unwrap();
    assert_eq!(file.load().unwrap(), changed);
}

#[test]
fn unreadable_settings_are_set_aside_not_lost() {
    for damaged in ["{ broken", "", "{\"primary\": {"] {
        let folder = tempfile::tempdir().unwrap();
        fs::write(folder.path().join("settings.json"), damaged).unwrap();
        let file = SettingsFile::inside(folder.path()).unwrap();
        assert_eq!(file.load().unwrap(), Settings::default(), "{damaged:?}");
        let kept = fs::read_to_string(folder.path().join("settings.unreadable.json")).unwrap();
        assert_eq!(kept, damaged);
    }
}

#[test]
fn history_lists_newest_first_and_never_reuses_a_number() {
    let folder = tempfile::tempdir().unwrap();
    let history = History::inside(folder.path()).unwrap();
    assert_eq!(history.next_take().unwrap(), TakeId(1));
    history.save(&dictated(9, 0)).unwrap();
    history.save(&dictated(10, 0)).unwrap();
    history
        .update(TakeId(9), |found| found.text = Some("Nine.".to_owned()))
        .unwrap();
    let listed = history.newest_first().unwrap();
    assert_eq!(
        listed.iter().map(|found| found.take).collect::<Vec<_>>(),
        [10, 9]
    );
    assert_eq!(listed[1].text.as_deref(), Some("Nine."));
    fs::write(history.recording(TakeId(11)), "").unwrap();
    assert_eq!(history.next_take().unwrap(), TakeId(12));
}

#[test]
fn recordings_are_forgotten_after_a_week() {
    let folder = tempfile::tempdir().unwrap();
    let history = History::inside(folder.path()).unwrap();
    for (take, age) in [(1, 8 * DAY), (2, 6 * DAY)] {
        history.save(&dictated(take, 10 * DAY - age)).unwrap();
        fs::write(history.recording(TakeId(take)), "").unwrap();
    }
    history.forget_old(10 * DAY).unwrap();
    assert!(!history.recording(TakeId(1)).exists());
    assert!(history.recording(TakeId(2)).exists());
    assert_eq!(history.newest_first().unwrap().len(), 1);
}

fn interrupted_recording(milliseconds: usize) -> Vec<u8> {
    let mut wav = b"RIFF\0\0\0\0WAVEfmt \x10\0\0\0".to_vec();
    wav.extend([0; 16]);
    wav.extend(b"FLLR\x04\0\0\0skipdata\0\0\0\0");
    wav.extend(vec![7; milliseconds * 32]);
    wav
}

#[test]
fn a_recording_interrupted_by_a_crash_is_recovered() {
    let folder = tempfile::tempdir().unwrap();
    let history = History::inside(folder.path()).unwrap();
    fs::write(history.recording(TakeId(1)), interrupted_recording(3_000)).unwrap();
    fs::write(history.recording(TakeId(2)), interrupted_recording(3_000)).unwrap();
    fs::write(folder.path().join("history/2.json"), "{ broken").unwrap();
    fs::write(history.recording(TakeId(3)), interrupted_recording(100)).unwrap();
    fs::write(folder.path().join("history/4.unfinished"), "").unwrap();
    history.recover_interrupted().unwrap();
    let kept = history.newest_first().unwrap();
    assert_eq!(
        kept.iter().map(|found| found.take).collect::<Vec<_>>(),
        [2, 1]
    );
    assert_eq!(kept[0].length_milliseconds, 3_000);
    let repaired = fs::read(history.recording(TakeId(1))).unwrap();
    assert_eq!(repaired[52..56], 96_000_u32.to_le_bytes());
    assert_eq!(
        fs::read_dir(folder.path().join("history")).unwrap().count(),
        4
    );
}

#[test]
fn a_late_update_cannot_bring_back_a_deleted_dictation() {
    let folder = tempfile::tempdir().unwrap();
    let history = History::inside(folder.path()).unwrap();
    history.save(&dictated(1, 0)).unwrap();
    std::thread::scope(|scope| {
        scope.spawn(|| {
            for _ in 0..200 {
                history
                    .update(TakeId(1), |found| found.length_milliseconds += 1)
                    .unwrap();
            }
        });
        history.remove(TakeId(1)).unwrap();
    });
    assert_eq!(history.find(TakeId(1)).unwrap(), None);
}

#[test]
fn a_second_copy_of_the_app_cannot_touch_the_same_folder() {
    let folder = tempfile::tempdir().unwrap();
    let first = Claim::on(folder.path()).unwrap();
    assert!(Claim::on(folder.path()).is_err());
    drop(first);
    assert!(Claim::on(folder.path()).is_ok());
}

#[test]
fn one_damaged_recording_neither_blocks_the_rest_nor_disappears() {
    let folder = tempfile::tempdir().unwrap();
    let history = History::inside(folder.path()).unwrap();
    fs::create_dir(history.recording(TakeId(1))).unwrap();
    fs::write(history.recording(TakeId(2)), vec![1; 40_000]).unwrap();
    fs::write(history.recording(TakeId(3)), interrupted_recording(3_000)).unwrap();
    history.recover_interrupted().unwrap();
    assert!(history.recording(TakeId(2)).exists());
    assert_eq!(history.newest_first().unwrap()[0].take, 3);
}

#[test]
fn a_whole_copy_left_by_a_crash_replaces_the_damaged_recording() {
    let folder = tempfile::tempdir().unwrap();
    let history = History::inside(folder.path()).unwrap();
    let copy = folder.path().join("history/rewritten-1.wav");
    fs::write(history.recording(TakeId(1)), interrupted_recording(900)).unwrap();
    fs::write(&copy, interrupted_recording(4_600)).unwrap();
    history.recover_interrupted().unwrap();
    assert_eq!(
        history.newest_first().unwrap()[0].length_milliseconds,
        4_600
    );
    assert!(!copy.exists());
    fs::write(&copy, "").unwrap();
    history.remove(TakeId(1)).unwrap();
    assert!(!copy.exists());
}
