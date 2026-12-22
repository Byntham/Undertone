mod comments;
mod core_purity;
mod dependencies;
mod suppressions;
mod time;

use crate::{Source, Violation};

pub(crate) type Rule = fn(&Source) -> Vec<Violation>;

pub(crate) const ALL: &[Rule] = &[
    comments::check,
    core_purity::check,
    dependencies::check,
    suppressions::check,
    time::check,
];
