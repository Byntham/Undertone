use undertone_core::vocabulary::{Entry, Vocabulary};

fn replacing(from: &str, to: &str) -> Vocabulary {
    Vocabulary::new(vec![Entry::Replacement {
        from: from.to_owned(),
        to: to.to_owned(),
    }])
}

#[test]
fn replacements_match_whole_words_in_any_case() {
    let vocabulary = replacing("tail scale", "Tailscale");
    assert_eq!(
        vocabulary.apply("Tail Scale, tail scales and tail scale."),
        "Tailscale, tail scales and Tailscale."
    );
}

#[test]
fn replacements_handle_symbols_and_accents() {
    assert_eq!(replacing("c++", "C++").apply("Use c++ now"), "Use C++ now");
    assert_eq!(
        replacing("ÉCOLE", "school").apply("une école"),
        "une school"
    );
}

#[test]
fn an_empty_replacement_changes_nothing() {
    assert_eq!(replacing("", "x").apply("same"), "same");
}
