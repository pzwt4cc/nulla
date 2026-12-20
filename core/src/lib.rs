pub mod buffer;
pub mod edit;
pub mod ffi;
pub mod indent;
pub mod search;
pub mod syntax;
pub mod types;
pub mod wrap;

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

        assert!(doc.find("привет", true, true, false));
        let (cur, total) = doc.match_stats("ПРИВЕТ", false);
        assert_eq!(cur, 1);
        assert_eq!(total, 1500);

        let replaced = doc.replace_all("привет", "Мир", false, 200);
        assert_eq!(replaced, 1500);
        let (_, after_total) = doc.match_stats("привет", false);
        assert_eq!(after_total, 0);
        assert!(doc.undo());
        let (_, restored_total) = doc.match_stats("привет", false);
        assert_eq!(restored_total, 1500);
    }

    #[test]
    fn case_sensitive_search_and_visible_matches() {
        let mut doc = NullaDoc::new();
        doc.set_text(b"Foo foo FOO foo", "main.txt");

        assert_eq!(doc.match_stats("Foo", true), (0, 1));
        assert_eq!(doc.match_stats("foo", true), (0, 2));
        assert_eq!(doc.match_stats("Foo", false), (0, 4));

        assert!(doc.find("foo", true, true, true));
        assert_eq!(doc.selection_range(), (4, 7));
        assert_eq!(doc.match_stats("foo", true), (1, 2));

        let _ = doc.build_viewport(0, 5, 0, 80, false);
        let vis_cs = doc.collect_viewport_matches("foo", true);
        assert_eq!(vis_cs.len(), 2);
        assert_eq!(vis_cs[0].is_active, 1);
        assert_eq!(vis_cs[1].is_active, 0);

        let vis_ci = doc.collect_viewport_matches("foo", false);
        assert_eq!(vis_ci.len(), 4);
    }

    #[test]
    fn matching_brackets_detection() {
        let mut doc = NullaDoc::new();
        doc.set_text(b"fn a() { [1, (2)] }", "main.rs");

        doc.set_selection(7, 7);
        assert_eq!(doc.matching_brackets(), Some((7, 18)));

        doc.set_selection(19, 19);
        assert_eq!(doc.matching_brackets(), Some((18, 7)));

        doc.set_selection(13, 13);
        assert_eq!(doc.matching_brackets(), Some((13, 15)));

        let _ = doc.build_viewport(0, 5, 0, 80, false);
        let (items, count) = doc.viewport_matching_brackets();
        assert_eq!(count, 2);
        assert_eq!((items[0].vis_row_idx, items[0].vis_col), (0, 13));
        assert_eq!((items[1].vis_row_idx, items[1].vis_col), (0, 15));

        doc.set_text(b"(", "main.rs");
        doc.set_selection(0, 0);
        assert_eq!(doc.matching_brackets(), None);
    }

    #[test]
    fn word_wrap_viewport_cursor_and_matches() {
        let mut doc = NullaDoc::new();
        doc.set_text(b"alpha beta gamma\nsecond", "notes.txt");
        assert_eq!(doc.total_vis_rows(10), 3);

        let snap = doc.build_viewport_wrapped(0, 10, 10, false);
        assert_eq!(snap.line_count, 3);
        let lines = unsafe { std::slice::from_raw_parts(snap.lines, snap.line_count) };
        assert_eq!(lines[0].is_wrap_cont, 0);
        assert_eq!(lines[1].is_wrap_cont, 1);
        assert_eq!(lines[1].line_idx, 0);
        assert_eq!(lines[2].is_wrap_cont, 0);
        assert_eq!(lines[2].line_idx, 1);

        doc.set_selection(12, 12);
        assert_eq!(doc.cursor_vis_pos_wrapped(10), (1, 6));
        doc.move_cursor_wrapped(MoveDir::Up, false, 10, 10);
        assert_eq!(doc.cursor_vis_pos_wrapped(10), (0, 5));
        doc.move_cursor_wrapped(MoveDir::Down, false, 10, 10);
        assert_eq!(doc.cursor_vis_pos_wrapped(10), (1, 6));
        doc.move_cursor_wrapped(MoveDir::Down, false, 10, 10);
        assert_eq!(doc.cursor_vis_pos_wrapped(10), (2, 6));

        let _ = doc.build_viewport_wrapped(0, 10, 10, false);
        let matches = doc.collect_viewport_matches("a", true);
        assert!(!matches.is_empty());

        let huge = "x".repeat(50_000);
        doc.set_text(huge.as_bytes(), "huge.txt");
        assert_eq!(doc.total_vis_rows(100), 500);
        let huge_snap = doc.build_viewport_wrapped(10, 5, 100, false);
        assert_eq!(huge_snap.line_count, 5);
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
        let (cur, total) = doc.match_stats("AA", false);
        assert_eq!(cur, 0);
        assert_eq!(total, 2);

        let line_hit = "needle_gap_".repeat(900);
        doc.set_text(line_hit.as_bytes(), "big2.txt");
        let (_, hits) = doc.match_stats("NEEDLE", false);
        assert_eq!(hits, 900);
        assert_eq!(doc.replace_all("needle", "ok", false, 500), 900);
        let (_, after) = doc.match_stats("needle", false);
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
        assert_eq!(
            doc.buf.slice_to_string(0, doc.buf.byte_len()),
            "  {\n      \n  }"
        );
        assert_eq!(doc.cursor, 10);
        assert!(doc.undo());
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), "  {}");
    }

    #[test]
    fn wrap_cache_handles_cyrillic_and_tabs_fast_path() {
        let mut doc = NullaDoc::new();
        // 10 Cyrillic chars = 20 bytes, 10 vis cols -> 1 row at cols=20 and cols=10.
        // 3 tabs = 3 bytes, 12 vis cols -> 2 rows at cols=10.
        // 11 Cyrillic chars = 22 bytes, 11 vis cols -> 2 rows at cols=10.
        doc.set_text("абвгдеёжзи\n\t\t\t\nабвгдеёжзий".as_bytes(), "notes.txt");
        assert_eq!(doc.total_vis_rows(20), 3);
        assert_eq!(doc.total_vis_rows(10), 5);
    }

    #[test]
    fn sql_detection_highlighting_and_keyword_format() {
        use crate::syntax::tokenize_window;
        use crate::types::{TokenKind, VisToken};

        let mut doc = NullaDoc::new();
        let src = concat!(
            "-- select from comment\n",
            "select u.id, u.order, 'select it''s from' as msg, \"select\" as q, `from` as m\n",
            "from public.users u\n",
            "/* multi\n",
            "select where */\n",
            "where u.active = true and u.age::int >= :min_age\n",
            "  and u.note = 'line1\n",
            "select line2';\n",
        );
        doc.set_text(src.as_bytes(), "query.sql");
        assert_eq!(doc.lang, LangId::Sql);
        assert_eq!(doc.lang.comment_prefix(), "--");

        // Content auto-detection without extension
        let mut doc2 = NullaDoc::new();
        doc2.set_text(b"select id from users where active = true;", "");
        assert_eq!(doc2.lang, LangId::Sql);

        // Tokenizer sanity check
        let mut toks: Vec<VisToken> = Vec::new();
        let st = tokenize_window(true, LangId::Sql, 0, r#"select 'a''b' "col" -- hi"#, true, &mut toks);
        assert_eq!(st, 0);
        assert_eq!(toks[0].kind, TokenKind::Keyword as u8);
        assert!(toks.iter().any(|t| t.kind == TokenKind::String as u8));
        assert!(toks.iter().any(|t| t.kind == TokenKind::Key as u8));
        assert!(toks.iter().any(|t| t.kind == TokenKind::Comment as u8));

        // Format keywords preserves strings, comments, quoted identifiers, dotted names, params
        assert!(doc.format_sql_keywords(false, 100));
        let formatted = doc.buf.slice_to_string(0, doc.buf.byte_len());
        let expected = concat!(
            "-- select from comment\n",
            "SELECT u.id, u.order, 'select it''s from' AS msg, \"select\" AS q, `from` AS m\n",
            "FROM public.users u\n",
            "/* multi\n",
            "select where */\n",
            "WHERE u.active = TRUE AND u.age::INT >= :min_age\n",
            "  AND u.note = 'line1\n",
            "select line2';\n",
        );
        assert_eq!(formatted, expected);

        // Running format again is a no-op
        assert!(!doc.format_sql_keywords(false, 200));

        // Undo reverts cleanly
        assert!(doc.undo());
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), src);

        // Partial selection inside multiline comment must not touch comment text
        let comment_select = src.find("select where").unwrap();
        doc.set_selection(comment_select, comment_select + "select where".len());
        assert!(!doc.format_sql_keywords(false, 300));
        // whole_doc=true formats entire document even with a partial selection
        assert!(doc.format_sql_keywords(true, 400));
        assert_eq!(doc.buf.slice_to_string(0, doc.buf.byte_len()), expected);

        // Live SQL keyword uppercasing while typing (off by default)
        let mut live = NullaDoc::new();
        live.set_text(b"", "live.sql");
        assert!(!live.sql_auto_uppercase);
        for (i, ch) in ["s", "e", "l", "e", "c", "t", " "].iter().enumerate() {
            live.type_text(ch, 1000 + i as u64);
        }
        assert_eq!(live.buf.slice_to_string(0, live.buf.byte_len()), "select ");

        live.set_text(b"", "live.sql");
        live.sql_auto_uppercase = true;
        for (i, ch) in ["s", "e", "l", "e", "c", "t", " "].iter().enumerate() {
            live.type_text(ch, 2000 + i as u64);
        }
        assert_eq!(live.buf.slice_to_string(0, live.buf.byte_len()), "SELECT ");

        // Must NOT uppercase inside -- comment or dotted identifier
        for (i, ch) in ["u", ".", "o", "r", "d", "e", "r", ","].iter().enumerate() {
            live.type_text(ch, 2100 + i as u64);
        }
        assert_eq!(live.buf.slice_to_string(0, live.buf.byte_len()), "SELECT u.order,");

        live.insert_newline_auto_indent(2200);
        for (i, ch) in ["-", "-", " ", "f", "r", "o", "m", " "].iter().enumerate() {
            live.type_text(ch, 2300 + i as u64);
        }
        assert_eq!(
            live.buf.slice_to_string(0, live.buf.byte_len()),
            "SELECT u.order,\n-- from "
        );

        live.insert_newline_auto_indent(2400);
        for (i, ch) in ["f", "r", "o", "m"].iter().enumerate() {
            live.type_text(ch, 2500 + i as u64);
        }
        live.insert_newline_auto_indent(2600);
        assert_eq!(
            live.buf.slice_to_string(0, live.buf.byte_len()),
            "SELECT u.order,\n-- from \nFROM\n"
        );

        // Multi-line SELECT ... FROM detection without extension
        let mut doc3 = NullaDoc::new();
        doc3.set_text(b"select\n    id,\n    name\nfrom users;\n", "");
        assert_eq!(doc3.lang, LangId::Sql);

        // Unclosed double-quoted identifier ending with escaped "" must stay non-code
        assert!(!crate::syntax::sql_is_code_position("\"foo\"\"", 0));
    }
}
