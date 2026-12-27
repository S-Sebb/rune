use super::{
    GLSL_STAGE_FRAGMENT, GLSL_STAGE_VERTEX, glsl_table, lookup_builtin_glsl,
    lookup_builtin_glsl_by_hash, lookup_builtin_glsl_key, register_effects_glsl_library,
    register_uber_glsl_library, source_hash,
};

#[test]
fn flat_uber_and_effects_glsl_archives_are_sorted_valid_and_match_digests() {
    let flat = include_str!("shaders/builtin_flat_webgl2.glsl");
    assert_eq!(
        rune_core::blake3::hash(flat.as_bytes()).to_hex().as_str(),
        glsl_table::FLAT_ARCHIVE_BLAKE3
    );
    for pair in glsl_table::FLAT_ENTRIES.windows(2) {
        assert!(pair[0].key < pair[1].key, "FLAT_ENTRIES must be sorted");
    }
    for entry in glsl_table::FLAT_ENTRIES {
        let st = lookup_builtin_glsl_key(entry.key)
            .unwrap_or_else(|| panic!("flat GLSL entry {:?} must resolve", entry.key));
        assert!(st.source.starts_with("#version 300 es\n"));
        assert!(!st.source.contains("#extension"));
    }

    let uber = include_str!("shaders/uber_webgl2.glsl");
    assert_eq!(
        rune_core::blake3::hash(uber.as_bytes()).to_hex().as_str(),
        glsl_table::UBER_ARCHIVE_BLAKE3
    );
    for pair in glsl_table::UBER_ENTRIES.windows(2) {
        assert!(pair[0].key < pair[1].key, "UBER_ENTRIES must be sorted");
    }
    register_uber_glsl_library();
    register_uber_glsl_library();
    for entry in glsl_table::UBER_ENTRIES {
        let st = lookup_builtin_glsl_key(entry.key)
            .unwrap_or_else(|| panic!("uber GLSL entry {:?} must resolve", entry.key));
        assert!(st.source.starts_with("#version 300 es\n"));
        assert!(!st.source.contains("#extension"));
    }

    let effects = include_str!("shaders/effects_webgl2.glsl");
    assert_eq!(
        rune_core::blake3::hash(effects.as_bytes()).to_hex().as_str(),
        glsl_table::EFFECTS_ARCHIVE_BLAKE3
    );
    for pair in glsl_table::EFFECTS_ENTRIES.windows(2) {
        assert!(pair[0].key < pair[1].key, "EFFECTS_ENTRIES must be sorted");
    }
    register_effects_glsl_library();
    register_effects_glsl_library();
    for entry in glsl_table::EFFECTS_ENTRIES {
        let st = lookup_builtin_glsl_key(entry.key)
            .unwrap_or_else(|| panic!("effects GLSL entry {:?} must resolve", entry.key));
        assert!(st.source.starts_with("#version 300 es\n"));
        assert!(!st.source.contains("#extension"));
    }
}

#[test]
fn mipmap_glsl_resolves_with_reflection_and_optional_entry_point() {
    let wgsl = crate::mipmap::DOWNSAMPLE_WGSL;
    let vs = lookup_builtin_glsl(wgsl, "vs_main", &[]).expect("mipmap vs_main");
    let fs = lookup_builtin_glsl(wgsl, "fs_main", &[]).expect("mipmap fs_main");
    assert_eq!(vs.stage, GLSL_STAGE_VERTEX);
    assert_eq!(fs.stage, GLSL_STAGE_FRAGMENT);
    assert_eq!(fs.textures.len(), 1);
    assert_eq!((fs.textures[0].tex_group, fs.textures[0].tex_binding), (0, 0));
    assert_eq!((fs.textures[0].samp_group, fs.textures[0].samp_binding), (0, 1));

    let hash = source_hash(wgsl);
    assert_eq!(
        lookup_builtin_glsl_by_hash(&hash, GLSL_STAGE_VERTEX, None, &[]),
        Some(vs)
    );
    assert_eq!(
        lookup_builtin_glsl_by_hash(&hash, GLSL_STAGE_FRAGMENT, None, &[]),
        Some(fs)
    );
}
