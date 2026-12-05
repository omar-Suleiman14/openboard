uniffi::setup_scaffolding!();

pub mod agent;
pub mod cli;
mod db;
mod error;
#[allow(clippy::missing_safety_doc)]
pub mod ffi;
mod model;
pub mod previous;
mod search;
mod store;
mod transfer;

pub use error::CoreError;
pub use model::{
    Cycle, Lane, Module, NewProject, Pin, PinKind, Priority, Project, TaskChange, TaskItem, TaskKind, TaskLabel,
    TaskStatus, ThemeMode,
};
pub use search::SearchResults;
pub use store::ProjectStore;
pub use transfer::{ImportMode, ImportSummary};

#[uniffi::export]
pub fn run_command_line(arguments: Vec<String>) -> i32 {
    cli::run(arguments)
}
