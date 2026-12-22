use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Deserialize, PartialEq, Eq, Serialize)]
pub enum Entry {
    Word(String),
    Replacement { from: String, to: String },
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Vocabulary {
    entries: Vec<Entry>,
}

impl Vocabulary {
    pub fn new(entries: Vec<Entry>) -> Self {
        Self { entries }
    }

    pub fn entries(&self) -> &[Entry] {
        &self.entries
    }

    pub fn spellings(&self) -> Vec<&str> {
        self.entries
            .iter()
            .map(|entry| match entry {
                Entry::Word(word) => word.as_str(),
                Entry::Replacement { to, .. } => to.as_str(),
            })
            .collect()
    }

    pub fn apply(&self, text: &str) -> String {
        self.entries
            .iter()
            .fold(text.to_owned(), |text, entry| match entry {
                Entry::Word(_) => text,
                Entry::Replacement { from, to } => replace_words(&text, from, to),
            })
    }
}

fn replace_words(text: &str, from: &str, to: &str) -> String {
    if from.is_empty() {
        return text.to_owned();
    }
    let mut replaced = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(character) = rest.chars().next() {
        let starts_word = !replaced.chars().next_back().is_some_and(is_word)
            || !from.chars().next().is_some_and(is_word);
        if let Some(after) = starts_word.then(|| strip_match(rest, from)).flatten() {
            replaced.push_str(to);
            rest = after;
        } else {
            replaced.push(character);
            rest = rest.get(character.len_utf8()..).unwrap_or_default();
        }
    }
    replaced
}

fn strip_match<'a>(text: &'a str, from: &str) -> Option<&'a str> {
    let mut remaining = text.chars();
    for expected in from.chars() {
        let actual = remaining.next()?;
        if !actual.to_lowercase().eq(expected.to_lowercase()) {
            return None;
        }
    }
    let after = remaining.as_str();
    let ends_word = !after.chars().next().is_some_and(is_word)
        || !from.chars().next_back().is_some_and(is_word);
    ends_word.then_some(after)
}

fn is_word(character: char) -> bool {
    character.is_alphanumeric() || character == '_'
}
