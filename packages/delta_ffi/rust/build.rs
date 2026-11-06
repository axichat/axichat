use sha2::{Digest, Sha256};
use std::path::PathBuf;

fn main() {
    let mut inputs = vec![
        ("/rust/Cargo.toml".to_owned(), PathBuf::from("Cargo.toml")),
        ("/rust/Cargo.lock".to_owned(), PathBuf::from("Cargo.lock")),
        ("/rust/build.rs".to_owned(), PathBuf::from("build.rs")),
        (
            "/tool/prepare_native.dart".to_owned(),
            PathBuf::from("../tool/prepare_native.dart"),
        ),
    ];
    println!("cargo:rerun-if-changed=patches");
    for entry in std::fs::read_dir("patches").expect("native patches missing") {
        let path = entry.expect("native patch entry").path();
        if path.is_file() {
            inputs.push((
                format!("/rust/{}", path.to_string_lossy().replace('\\', "/")),
                path,
            ));
        }
    }
    inputs.sort_by(|left, right| left.0.cmp(&right.0));
    let manifest = std::fs::read_to_string("Cargo.toml").expect("native manifest missing");
    let revisions = manifest
        .split("rev = \"")
        .skip(1)
        .map(|part| part.split('"').next().unwrap())
        .collect::<std::collections::BTreeSet<_>>();
    assert_eq!(revisions.len(), 1, "native source revision is ambiguous");
    let mut hash = Sha256::new();
    hash.update(
        revisions
            .first()
            .expect("native source revision missing")
            .as_bytes(),
    );
    for (name, path) in inputs {
        println!("cargo:rerun-if-changed={}", path.display());
        hash.update(name.as_bytes());
        hash.update(std::fs::read(path).expect("native preparation input missing"));
    }
    let expected = format!("{:x}", hash.finalize());
    let actual = std::fs::read_to_string(".prepared/deltachat/.axichat-prepared")
        .expect("Run native source preparation before Cargo");
    assert_eq!(actual, expected, "Prepared native source is stale");
}
