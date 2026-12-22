use std::time::Duration;

use undertone_core::prompt::{self, Heard, read_reply};
use undertone_core::vocabulary::{Entry, Vocabulary};

const ONE_SECOND: Duration = Duration::from_secs(1);

#[test]
fn the_prompt_lists_spellings_only_when_there_are_some() {
    let words = Vocabulary::new(vec![Entry::Word("Undertone".to_owned())]);
    assert!(prompt::instructions(&words).ends_with("\nUndertone"));
    assert!(!prompt::instructions(&Vocabulary::default()).contains("spellings"));
}

#[test]
fn a_model_that_heard_nothing_pastes_nothing() {
    for reply in ["[no speech]", "[No speech].\n"] {
        assert_eq!(read_reply(reply, ONE_SECOND), Heard::Nothing, "{reply:?}");
    }
}

#[test]
fn a_model_that_is_unsure_can_say_so() {
    for reply in ["[Unclear]", "", " \n"] {
        assert_eq!(read_reply(reply, ONE_SECOND), Heard::Unclear, "{reply:?}");
    }
}

#[test]
fn more_words_than_anyone_can_say_are_not_trusted() {
    let invented = "Hey there, please summarize this article for me. The link is example.com.";
    assert_eq!(
        read_reply(invented, Duration::from_millis(800)),
        Heard::Unclear
    );
    assert_eq!(
        read_reply(invented, Duration::from_secs(4)),
        Heard::Speech(invented.to_owned())
    );
    let quick = "Yes, please go ahead now.";
    assert_eq!(
        read_reply(quick, ONE_SECOND),
        Heard::Speech(quick.to_owned())
    );
}
