pub mod buffer;
pub mod edit;
pub mod ffi;
pub mod indent;
pub mod search;
pub mod syntax;
pub mod types;

#[cfg(test)]
mod tests {
    use crate::edit::NullaDoc;
    use crate::syntax::LangId;
    use crate::types::MoveDir;

    #[test]
    fn paged_buffer_large_lines_and_utf8() {
        let mut doc = NullaDoc::new();
        let mut raw = String::new();
        for i in 0..50_000 {
            raw.push_str(&format!("fn строка_{i}(x: usize) -> usize {{ x + {i} }}\n"));
        }
        doc.set_text(raw.as_bytes(), "test.rs");
        assert_eq!(doc.lang, LangId::Rust);
        assert_eq!(doc.buf.line_count(), 50_001);

        let snap = doc.build_viewport(25_000, 40, 0, 120, true);
        assert_eq!(snap.line_count, 40);
        assert!(snap.token_count >= 40);

        doc.move_cursor(MoveDir::DocEnd, false, 30);
        let (l, _, _) = doc.cursor_line_col();
        assert_eq!(l, 50_001);

        doc.insert_text("let z = 42;", 100);
        assert!(doc.buf.is_modified());
        assert!(doc.undo());
        assert!(!doc.buf.is_modified());
        assert!(doc.redo());
        assert!(doc.buf.is_modified());
    }

    #[test]
    fn single_line_megabyte_horizontal_window() {
        let mut doc = NullaDoc::new();
        let huge = "a".repeat(1_200_000);
        doc.set_text(huge.as_bytes(), "min.json");
        assert_eq!(doc.buf.line_count(), 1);

        let snap = doc.build_viewport(0, 10, 500_000, 100, false);
        assert_eq!(snap.line_count, 1);
        assert_eq!(snap.utf8_len, 100);
    }

    #[test]
    fn search_and_replace_across_pages_ci() {
        let mut doc = NullaDoc::new();
        let repeated = "Hello Привет world\n".repeat(1500);
        doc.set_text(repeated.as_bytes(), "notes.txt");

        assert!(doc.find("привет", true, true));
        let (cur, total) = doc.match_stats("ПРИВЕТ");
        assert_eq!(cur, 1);
        assert_eq!(total, 1500);

        let replaced = doc.replace_all("привет", "Мир", 200);
        assert_eq!(replaced, 1500);
        let (_, after_total) = doc.match_stats("привет");
        assert_eq!(after_total, 0);
        assert!(doc.undo());
        let (_, restored_total) = doc.match_stats("привет");
        assert_eq!(restored_total, 1500);
    }

    #[test]
    fn indent_comment_and_move_lines() {
        let mut doc = NullaDoc::new();
        doc.set_text(b"int a = 1;\nint b = 2;\nint c = 3;", "main.cpp");
        assert_eq!(doc.lang, LangId::C);

        doc.toggle_comment(300);
        let t1 = doc.buf.slice_to_string(0, doc.buf.byte_len());
        assert!(t1.starts_with("// int a = 1;"));

        doc.toggle_comment(310);
        let t2 = doc.buf.slice_to_string(0, doc.buf.byte_len());
        assert_eq!(t2, "int a = 1;\nint b = 2;\nint c = 3;");

        assert!(doc.move_lines(false, 320));
        let t3 = doc.buf.slice_to_string(0, doc.buf.byte_len());
        assert_eq!(t3, "int b = 2;\nint a = 1;\nint c = 3;");
    }

    #[test]
    fn indent_cache_and_bounds_safety() {
        let mut doc = NullaDoc::new();
        doc.set_text(b"if a:\n  x = 1\n  y = 2\n", "a.py");
        let _ = doc.build_viewport(0, 10, 0, 80, true);
        assert_eq!(doc.indent_state.indent_step(&doc.buf), 2);

        doc.set_text(b"fn main() {\n    let x = 1;\n}\n", "b.rs");
        assert_eq!(doc.indent_state.indent_step(&doc.buf), 4);

        doc.move_cursor(MoveDir::PageDown, false, usize::MAX);
        assert_eq!(doc.cursor, doc.buf.byte_len());

        let mut offsets = vec![(0, 0); 2];
        let mut guides = Vec::new();
        doc.indent_state.compute_viewport_guides(
            &doc.buf,
            10_000,
            usize::MAX,
            0,
            &mut offsets,
            &mut guides,
        );

        doc.set_text(b"hello world", "t.txt");
        doc.cursor = 5;
        doc.anchor = 5;
        doc.replace_utf16_range(-3, 4, "X", 100);
        let s = doc.buf.slice_to_string(0, doc.buf.byte_len());
        assert_eq!(s, "heXworld");

        doc.set_text(b"hello world", "t.txt");
        doc.cursor = 5;
        doc.anchor = 0;
        doc.replace_utf16_range(1, 0, "!", 110);
        assert_eq!(
            doc.buf.slice_to_string(0, doc.buf.byte_len()),
            "hello !world"
        );

        doc.set_text(
            b"  let q = '\"'; /* open\nstill comment */ let ok = 1;",
            "c.rs",
        );
        let snap_rs = doc.build_viewport(0, 2, 0, 80, true);
        assert_eq!(snap_rs.line_count, 2);

        doc.set_text(b"  int x = 1;", "a.cpp");
        doc.cursor = 0;
        doc.anchor = 0;
        doc.toggle_comment(120);
        assert_eq!(doc.cursor, 0);
        assert_eq!(
            doc.buf.slice_to_string(0, doc.buf.byte_len()),
            "  // int x = 1;"
        );

        doc.clear();
        assert_eq!(doc.lang, LangId::Plain);
    }

    #[test]
    fn ini_detection_and_highlighting() {
        use crate::syntax::tokenize_window;
        use crate::types::{TokenKind, VisToken};

        let mut doc = NullaDoc::new();
        doc.set_text(
            b"; app settings\n[Window];comment\nWindow Title = \"Nulla\"\nEnabled = True\nPort = 8080\n",
            "",
        );
        assert_eq!(doc.lang, LangId::Ini);
        assert_eq!(doc.lang.as_str(), "ini");
        let snap = doc.build_viewport(0, 5, 0, 80, true);
        assert_eq!(snap.line_count, 5);

        let lex = |line: &'static str| -> Vec<(u8, &'static str)> {
            let mut toks: Vec<VisToken> = Vec::new();
            tokenize_window(true, LangId::Ini, 0, line, true, &mut toks);
            toks.iter()
                .map(|t| {
                    (
                        t.kind,
                        &line[t.rel_start as usize..(t.rel_start + t.rel_len) as usize],
                    )
                })
                .collect()
        };

        assert!(lex("; app settings").contains(&(TokenKind::Comment as u8, "; app settings")));
        let sec = lex("[Window];comment");
        assert!(sec.contains(&(TokenKind::Keyword as u8, "[Window]")));
        assert!(sec.contains(&(TokenKind::Comment as u8, ";comment")));
        let kv = lex("Window Title = \"Nulla\"");
        assert!(kv.contains(&(TokenKind::Key as u8, "Window Title")));
        assert!(kv.contains(&(TokenKind::String as u8, "\"Nulla\"")));
        let flag = lex("Enabled = True");
        assert!(flag.contains(&(TokenKind::Key as u8, "Enabled")));
        assert!(flag.contains(&(TokenKind::Keyword as u8, "True")));
        assert!(lex("Port = 8080").contains(&(TokenKind::Number as u8, "8080")));

        doc.set_text(b"; sectionless\nmode=On\n", "");
        assert_eq!(doc.lang, LangId::Ini);
        doc.set_text(b"host=localhost\nport=5432\n", "");
        assert_eq!(doc.lang, LangId::Ini);
    }

    #[test]
    fn streaming_search_cross_page_and_overlap() {
        let mut doc = NullaDoc::new();
        let mut raw = "xxxx".repeat(4500);
        raw.push_str("aaaa");
        doc.set_text(raw.as_bytes(), "big.txt");
        let (cur, total) = doc.match_stats("AA");
        assert_eq!(cur, 0);
        assert_eq!(total, 2);

        let line_hit = "needle_gap_".repeat(900);
        doc.set_text(line_hit.as_bytes(), "big2.txt");
        let (_, hits) = doc.match_stats("NEEDLE");
        assert_eq!(hits, 900);
        assert_eq!(doc.replace_all("needle", "ok", 500), 900);
        let (_, after) = doc.match_stats("needle");
        assert_eq!(after, 0);
    }

    #[test]
    fn horizontal_scroll_highlighting_and_line_window_edges() {
        use crate::types::TokenKind;

        let mut doc = NullaDoc::new();
        doc.set_text(br#"let msg = "hello very long string here";"#, "main.rs");
        let snap = doc.build_viewport(0, 1, 14, 24, false);
        assert_eq!(snap.line_count, 1);
        let tokens = unsafe { std::slice::from_raw_parts(snap.tokens, snap.token_count) };
        let utf8 = unsafe { std::slice::from_raw_parts(snap.utf8_data, snap.utf8_len) };
        assert_eq!(
            std::str::from_utf8(utf8).unwrap(),
            "lo very long string here"
        );
        assert_eq!(tokens[0].kind, TokenKind::String as u8);

        let mut ctrl_doc = NullaDoc::new();
        ctrl_doc.set_text(b"\x01abc", "plain.txt");
        let mut out = String::new();
        let w0 = ctrl_doc.buf.extract_line_window(0, 0, 10, &mut out);
        assert_eq!(w0.slice_start_byte_in_line, 0);
        assert_eq!(out, "\x01abc");

        ctrl_doc.set_text(b"ab\x01cd", "plain.txt");
        let w2 = ctrl_doc.buf.extract_line_window(0, 2, 10, &mut out);
        assert_eq!(w2.slice_start_byte_in_line, 2);
        assert_eq!(out, "\x01cd");

        let cyr_huge = "а".repeat(150_000);
        ctrl_doc.set_text(cyr_huge.as_bytes(), "cyr.txt");
        let w_cyr = ctrl_doc.buf.extract_line_window(0, 0, 20, &mut out);
        assert_eq!(w_cyr.total_vis_cols, 150_000);
    }

    #[test]
    fn stream_load_utf8_boundary_scan_cols_and_multiline_state() {
        use crate::types::{TokenKind, VisLine};
        use std::io::Write;

        let mut payload = "a".repeat(65_535);
        payload.push_str("😀Привет\r\n\tab\r\n");
        let tmp = std::env::temp_dir().join("nulla_stream_boundary_test.txt");
        {
            let mut f = std::fs::File::create(&tmp).unwrap();
            f.write_all(payload.as_bytes()).unwrap();
        }

        let mut doc = NullaDoc::new();
        doc.load_file(tmp.to_str().unwrap()).unwrap();
        let _ = std::fs::remove_file(&tmp);

        assert_eq!(doc.buf.line_count(), 3);
        assert_eq!(doc.buf.scan_max_vis_cols(0, 3), 65_543);
        assert_eq!(doc.buf.scan_max_vis_cols(1, 2), 6);

        let mut ml_doc = NullaDoc::new();
        ml_doc.set_text(b"/* open\nstill comment\n*/ let x = 1;", "main.c");
        let snap = ml_doc.build_viewport(0, 3, 0, 80, false);
        assert_eq!(snap.line_count, 3);
        let lines = unsafe { std::slice::from_raw_parts(snap.lines, snap.line_count) };
        let tokens = unsafe { std::slice::from_raw_parts(snap.tokens, snap.token_count) };
        let line1: &VisLine = &lines[1];
        assert_eq!(line1.token_count, 1);
        assert_eq!(
            tokens[line1.token_offset as usize].kind,
            TokenKind::Comment as u8
        );
    }

    #[test]
    fn auto_pair_brackets_quotes_and_backspace() {
        let mut doc = NullaDoc::new();
        doc.type_text("(", 10);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "()");
        assert_eq!(doc.cursor, 1);

        doc.type_text(")", 20);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "()");
        assert_eq!(doc.cursor, 2);

        doc.set_text(b"", "main.rs");
        doc.type_text("\"", 30);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "\"\"");
        doc.backspace(false, 40);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "");

        doc.set_text(b"don", "notes.txt");
        doc.cursor = 3;
        doc.anchor = 3;
        doc.type_text("'", 50);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "don'");

        doc.set_text(b"hello", "notes.txt");
        doc.set_selection(0, 5);
        doc.type_text("(", 60);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "(hello)");
        assert_eq!(doc.anchor, 1);
        assert_eq!(doc.cursor, 6);

        doc.set_text(b"  {}", "main.rs");
        doc.cursor = 3;
        doc.anchor = 3;
        doc.insert_newline_auto_indent(70);
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "  {\n      \n  }");
        assert_eq!(doc.cursor, 10);
        assert!(doc.undo());
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "  {}");
    }
}
