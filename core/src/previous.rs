use std::fs;
use std::io;
use std::path::Path;

pub const NAME: &str = "OpenAgile";

pub const EXPORT_FORMAT: &str = "openagile";

pub fn adopt_data(store_path: &Path) -> io::Result<bool> {
    let (Some(folder), Some(store_name)) = (store_path.parent(), store_path.file_name()) else {
        return Ok(false);
    };
    let Some(old_folder) = folder.parent().map(|parent| parent.join(NAME)) else {
        return Ok(false);
    };
    let old_store = format!("{NAME}.sqlite");
    if store_path.exists() || !old_folder.join(&old_store).is_file() {
        return Ok(false);
    }
    fs::create_dir_all(folder)?;
    copy_folder(&old_folder, folder, &old_store, &store_name.to_string_lossy())?;
    Ok(true)
}

fn copy_folder(from: &Path, to: &Path, old_store: &str, new_store: &str) -> io::Result<()> {
    for entry in fs::read_dir(from)? {
        let entry = entry?;
        let name = entry.file_name().to_string_lossy().into_owned();
        let target = match name.strip_prefix(old_store) {
            Some(suffix) => to.join(format!("{new_store}{suffix}")),
            None => to.join(&name),
        };
        if entry.file_type()?.is_dir() {
            fs::create_dir_all(&target)?;
            copy_folder(&entry.path(), &target, old_store, new_store)?;
        } else if !target.exists() {
            fs::copy(entry.path(), &target)?;
        }
    }
    Ok(())
}

#[uniffi::export]
pub fn adopt_previous_data(store_path: String) -> bool {
    adopt_data(Path::new(&store_path)).unwrap_or(false)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn copies_the_previous_data_folder_once_and_leaves_it_in_place() {
        let root = std::env::temp_dir().join(format!("openboard-previous-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let old = root.join(NAME);
        fs::create_dir_all(old.join("Backups")).unwrap();
        fs::write(old.join("OpenAgile.sqlite"), "db").unwrap();
        fs::write(old.join("OpenAgile.sqlite-wal"), "wal").unwrap();
        fs::write(old.join("Backups").join("2026-12-01.json"), "{}").unwrap();

        let store = root.join("OpenBoard").join("OpenBoard.sqlite");
        assert!(adopt_data(&store).unwrap());
        assert_eq!(fs::read_to_string(&store).unwrap(), "db");
        assert_eq!(fs::read_to_string(root.join("OpenBoard/OpenBoard.sqlite-wal")).unwrap(), "wal");
        assert!(root.join("OpenBoard/Backups/2026-12-01.json").is_file());
        assert!(old.join("OpenAgile.sqlite").is_file(), "the old folder stays");

        fs::write(old.join("OpenAgile.sqlite"), "newer").unwrap();
        assert!(!adopt_data(&store).unwrap());
        assert_eq!(fs::read_to_string(&store).unwrap(), "db");
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn does_nothing_without_previous_data() {
        let root = std::env::temp_dir().join(format!("openboard-none-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let store = root.join("OpenBoard").join("OpenBoard.sqlite");
        assert!(!adopt_data(&store).unwrap());
        assert!(!root.exists());
    }
}
