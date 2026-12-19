#![forbid(unsafe_code)]

use crate::edit::NullaDoc;
use crate::search;
use crate::syntax::{tokenize_window, LangId};
use crate::types::{
    char_vis_width, MoveDir, ViewportSnapshot, VisBracket, VisLine, VisMatch, VisToken,
};

const MAX_WRAP_EXACT_LINE_BYTES: usize = 16_384;
const MAX_BRACKET_SCAN_BYTES: usize = 131_072;

fn for_each_wrap_segment<F>(line_str: &str, wrap_cols: usize, mut f: F)
where
    F: FnMut(usize, usize, usize),
{
    let cols = wrap_cols.max(8);
    if line_str.is_empty() {
        f(0, 0, 0);
        return;
    }
    let mut row_start_byte = 0usize;
    let mut row_start_vis = 0usize;
    let mut vis_col = 0usize;
    let mut last_break: Option<(usize, usize)> = None;

    for (ci, ch) in line_str.char_indices() {
        let w = char_vis_width(ch, vis_col);
        if vis_col > row_start_vis && (vis_col - row_start_vis) + w > cols {
            if let Some((brk_byte, brk_vis)) = last_break.take() {
                if brk_byte > row_start_byte {
                    f(row_start_byte, brk_byte, row_start_vis);
                    row_start_byte = brk_byte;
                    row_start_vis = brk_vis;
                }
            }
            if vis_col > row_start_vis && (vis_col - row_start_vis) + w > cols {
                f(row_start_byte, ci, row_start_vis);
                row_start_byte = ci;
                row_start_vis = vis_col;
                last_break = None;
            }
        }
        vis_col += w;
        if matches!(ch, ' ' | '\t') {
            let after = ci + ch.len_utf8();
            if after < line_str.len() {
                last_break = Some((after, vis_col));
            }
        }
    }
    f(row_start_byte, line_str.len(), row_start_vis);
}

fn count_wrap_rows(line_str: &str, wrap_cols: usize) -> usize {
    let mut count = 0usize;
    for_each_wrap_segment(line_str, wrap_cols, |_, _, _| count += 1);
    count.max(1)
}

#[inline]
fn wrap_rows_for_slice(line_str: &str, cols: usize) -> usize {
    // Non-tab UTF-8 chars always satisfy char_vis_width <= len_utf8.
    if line_str.len() <= cols && !line_str.as_bytes().contains(&b'\t') {
        return 1;
    }
    count_wrap_rows(line_str, cols)
}

fn str_vis_width(s: &str, start_vis_col: usize) -> usize {
    let mut col = start_vis_col;
    for ch in s.chars() {
        col += char_vis_width(ch, col);
    }
    col - start_vis_col
}

fn prev_boundary_in_str(s: &str, byte_off: usize) -> usize {
    let mut b = byte_off.min(s.len());
    if b == 0 {
        return 0;
    }
    b -= 1;
    while b > 0 && !s.is_char_boundary(b) {
        b -= 1;
    }
    b
}

fn vis_col_to_byte_in_seg(
    seg_str: &str,
    seg_start_vis: usize,
    target_vis_in_row: usize,
    is_last_sub_row: bool,
) -> usize {
    if seg_str.is_empty() || target_vis_in_row == 0 {
        return 0;
    }
    let target_abs_vis = seg_start_vis + target_vis_in_row;
    let mut col = seg_start_vis;
    for (rel, ch) in seg_str.char_indices() {
        let w = char_vis_width(ch, col);
        if col + w > target_abs_vis {
            return rel;
        }
        col += w;
        if col == target_abs_vis {
            let next = rel + ch.len_utf8();
            if next < seg_str.len() || is_last_sub_row {
                return next;
            }
            return rel;
        }
    }
    if is_last_sub_row {
        seg_str.len()
    } else {
        prev_boundary_in_str(seg_str, seg_str.len())
    }
}

fn bracket_partner(b: u8) -> Option<(u8, bool)> {
    match b {
        b'(' => Some((b')', true)),
        b'[' => Some((b']', true)),
        b'{' => Some((b'}', true)),
        b')' => Some((b'(', false)),
        b']' => Some((b'[', false)),
        b'}' => Some((b'{', false)),
        _ => None,
    }
}

impl NullaDoc {
    pub fn ensure_wrap_cache(&mut self, wrap_cols: usize) -> usize {
        let cols = wrap_cols.max(8);
        let rev = self.buf.revision();
        if self.wrap_cols == cols && self.wrap_rev == rev && !self.wrap_row_offsets.is_empty() {
            return self.wrap_total_rows;
        }

        let line_count = self.buf.line_count();
        self.wrap_row_offsets.clear();
        self.wrap_row_offsets.reserve(line_count + 1);
        self.wrap_row_offsets.push(0);

        let mut line_idx = 0usize;
        let mut total_rows = 0usize;
        let mut cur_line_start_abs = 0usize;
        let mut page_abs_start = 0usize;

        for p_idx in 0..self.buf.pages().len() {
            let plen = self.buf.pages()[p_idx].buf.len();
            let nl_count = self.buf.pages()[p_idx].newlines.len();
            for nl_k in 0..nl_count {
                let nl_local = self.buf.pages()[p_idx].newlines[nl_k] as usize;
                let abs_nl = page_abs_start + nl_local;
                let line_len = abs_nl - cur_line_start_abs;
                let ascii_simple =
                    self.buf.pages()[p_idx].ascii_simple && cur_line_start_abs >= page_abs_start;
                let rows = if (ascii_simple && line_len <= cols) || (line_len * 4 <= cols) {
                    1
                } else if cur_line_start_abs >= page_abs_start
                    && line_len <= MAX_WRAP_EXACT_LINE_BYTES
                {
                    let start_local = cur_line_start_abs - page_abs_start;
                    wrap_rows_for_slice(&self.buf.pages()[p_idx].buf[start_local..nl_local], cols)
                } else if line_len <= MAX_WRAP_EXACT_LINE_BYTES {
                    self.buf.copy_range_into(
                        cur_line_start_abs,
                        abs_nl,
                        &mut self.scratch_line_full,
                    );
                    wrap_rows_for_slice(&self.scratch_line_full, cols)
                } else {
                    self.buf
                        .scan_max_vis_cols(line_idx, 1)
                        .div_ceil(cols)
                        .max(1)
                };
                total_rows += rows;
                self.wrap_row_offsets.push(total_rows);
                line_idx += 1;
                cur_line_start_abs = abs_nl + 1;
            }
            page_abs_start += plen;
        }

        let tail_len = self.buf.byte_len().saturating_sub(cur_line_start_abs);
        let tail_rows = if tail_len * 4 <= cols {
            1
        } else if tail_len <= MAX_WRAP_EXACT_LINE_BYTES {
            self.buf.copy_range_into(
                cur_line_start_abs,
                self.buf.byte_len(),
                &mut self.scratch_line_full,
            );
            wrap_rows_for_slice(&self.scratch_line_full, cols)
        } else {
            self.buf
                .scan_max_vis_cols(line_idx, 1)
                .div_ceil(cols)
                .max(1)
        };
        total_rows += tail_rows;
        self.wrap_row_offsets.push(total_rows);

        self.wrap_rev = rev;
        self.wrap_cols = cols;
        self.wrap_total_rows = total_rows;
        total_rows
    }

    pub fn total_vis_rows(&mut self, wrap_cols: usize) -> usize {
        if wrap_cols == 0 {
            self.buf.line_count().max(1)
        } else {
            self.ensure_wrap_cache(wrap_cols)
        }
    }

    pub fn vis_row_to_logical_line(&mut self, vis_row: usize, wrap_cols: usize) -> usize {
        if wrap_cols == 0 {
            return vis_row.min(self.buf.line_count().saturating_sub(1));
        }
        let total = self.ensure_wrap_cache(wrap_cols);
        if total == 0 {
            return 0;
        }
        let clamped = vis_row.min(total - 1);
        self.wrap_row_offsets
            .partition_point(|&r| r <= clamped)
            .saturating_sub(1)
            .min(self.buf.line_count().saturating_sub(1))
    }

    pub fn cursor_vis_pos_wrapped(&mut self, wrap_cols: usize) -> (usize, usize) {
        if wrap_cols == 0 {
            let (line_idx, line_start) = self.buf.byte_to_line(self.cursor);
            let (_, vis_col) = self.buf.cols_in_line(line_start, self.cursor);
            return (line_idx, vis_col);
        }
        let cols = wrap_cols.max(8);
        self.ensure_wrap_cache(cols);
        let (line_idx, line_start) = self.buf.byte_to_line(self.cursor);
        let (_, line_end) = self.buf.line_byte_range(line_idx);
        let line_len = line_end - line_start;
        let base_row = *self.wrap_row_offsets.get(line_idx).unwrap_or(&0);
        let next_row = *self
            .wrap_row_offsets
            .get(line_idx + 1)
            .unwrap_or(&(base_row + 1));
        let row_count = next_row.saturating_sub(base_row).max(1);

        if line_len <= MAX_WRAP_EXACT_LINE_BYTES {
            self.buf
                .copy_range_into(line_start, line_end, &mut self.scratch_line_full);
            let rel = self.cursor.saturating_sub(line_start).min(line_len);
            let mut sub_idx = 0usize;
            let mut found = (base_row, 0usize);
            let mut cur_row = 0usize;
            for_each_wrap_segment(&self.scratch_line_full, cols, |s, e, start_vis| {
                let is_last = cur_row + 1 == row_count;
                if sub_idx == cur_row && (is_last || rel < e) {
                    let (_, vc) = self.buf.cols_in_line(line_start, self.cursor);
                    found = (base_row + cur_row, vc.saturating_sub(start_vis));
                    sub_idx = usize::MAX;
                } else if sub_idx == cur_row {
                    sub_idx += 1;
                }
                let _ = s;
                cur_row += 1;
            });
            found
        } else {
            let (_, vis_col) = self.buf.cols_in_line(line_start, self.cursor);
            let sub = (vis_col / cols).min(row_count - 1);
            (base_row + sub, vis_col - sub * cols)
        }
    }

    pub fn hit_test_wrapped(
        &mut self,
        wrap_cols: usize,
        vis_row: usize,
        vis_col_in_row: usize,
    ) -> usize {
        if wrap_cols == 0 {
            return self.hit_test_byte(vis_row, vis_col_in_row);
        }
        let cols = wrap_cols.max(8);
        let total = self.ensure_wrap_cache(cols);
        if total == 0 {
            return 0;
        }
        let clamped_row = vis_row.min(total - 1);
        let line_idx = self
            .wrap_row_offsets
            .partition_point(|&r| r <= clamped_row)
            .saturating_sub(1);
        let base_row = self.wrap_row_offsets[line_idx];
        let next_row = self.wrap_row_offsets[line_idx + 1];
        let row_count = next_row.saturating_sub(base_row).max(1);
        let target_sub = clamped_row - base_row;
        let (line_start, line_end) = self.buf.line_byte_range(line_idx);
        let line_len = line_end - line_start;

        if line_len <= MAX_WRAP_EXACT_LINE_BYTES {
            self.buf
                .copy_range_into(line_start, line_end, &mut self.scratch_line_full);
            let mut result = line_start;
            let mut cur_row = 0usize;
            for_each_wrap_segment(&self.scratch_line_full, cols, |s, e, start_vis| {
                if cur_row == target_sub {
                    let is_last = cur_row + 1 == row_count;
                    let rel = vis_col_to_byte_in_seg(
                        &self.scratch_line_full[s..e],
                        start_vis,
                        vis_col_in_row,
                        is_last,
                    );
                    result = line_start + s + rel;
                }
                cur_row += 1;
            });
            result
        } else {
            let abs_col = target_sub * cols + vis_col_in_row.min(cols.saturating_sub(1));
            self.buf.line_vis_col_to_byte(line_idx, abs_col)
        }
    }

    pub fn select_word_wrapped(&mut self, wrap_cols: usize, vis_row: usize, vis_col_in_row: usize) {
        if wrap_cols == 0 {
            self.select_word_at(vis_row, vis_col_in_row);
            return;
        }
        let pos = self.hit_test_wrapped(wrap_cols, vis_row, vis_col_in_row);
        let (line_idx, _) = self.buf.byte_to_line(pos);
        let (_, abs_vis) = self.byte_to_line_vis_col(pos);
        self.select_word_at(line_idx, abs_vis);
    }

    pub fn move_cursor_wrapped(
        &mut self,
        dir: MoveDir,
        extend: bool,
        page_lines: usize,
        wrap_cols: usize,
    ) {
        if wrap_cols == 0 {
            self.move_cursor(dir, extend, page_lines);
            return;
        }
        if !extend && self.has_selection() && matches!(dir, MoveDir::Left | MoveDir::Right) {
            self.move_cursor(dir, false, page_lines);
            return;
        }
        let cols = wrap_cols.max(8);
        let step_pages = page_lines.max(1);

        match dir {
            MoveDir::Up | MoveDir::Down | MoveDir::PageUp | MoveDir::PageDown => {
                let total_rows = self.ensure_wrap_cache(cols);
                let (cur_row, cur_col_in_row) = self.cursor_vis_pos_wrapped(cols);
                let target_col = match self.desired_vis_col {
                    Some(c) => c,
                    None => {
                        self.desired_vis_col = Some(cur_col_in_row);
                        cur_col_in_row
                    }
                };
                let max_row = total_rows.saturating_sub(1);
                let new_pos = match dir {
                    MoveDir::Up => {
                        if cur_row == 0 {
                            self.desired_vis_col = None;
                            0
                        } else {
                            self.hit_test_wrapped(cols, cur_row - 1, target_col)
                        }
                    }
                    MoveDir::Down => {
                        if cur_row >= max_row {
                            self.desired_vis_col = None;
                            self.buf.byte_len()
                        } else {
                            self.hit_test_wrapped(cols, cur_row + 1, target_col)
                        }
                    }
                    MoveDir::PageUp => {
                        self.hit_test_wrapped(cols, cur_row.saturating_sub(step_pages), target_col)
                    }
                    MoveDir::PageDown => self.hit_test_wrapped(
                        cols,
                        cur_row.saturating_add(step_pages).min(max_row),
                        target_col,
                    ),
                    _ => self.cursor,
                };
                self.finish_move(new_pos, extend);
            }
            MoveDir::Home | MoveDir::End => {
                self.desired_vis_col = None;
                let (cur_row, _) = self.cursor_vis_pos_wrapped(cols);
                let line_idx = self.vis_row_to_logical_line(cur_row, cols);
                let (ls, le) = self.buf.line_byte_range(line_idx);
                let line_len = le - ls;
                let base_row = self.wrap_row_offsets[line_idx];
                let next_row = self.wrap_row_offsets[line_idx + 1];
                let row_count = next_row.saturating_sub(base_row).max(1);
                let target_sub = cur_row - base_row;

                if dir == MoveDir::Home && target_sub == 0 {
                    self.move_cursor(MoveDir::Home, extend, page_lines);
                    return;
                }
                if dir == MoveDir::End && target_sub + 1 >= row_count {
                    self.finish_move(le, extend);
                    return;
                }

                let new_pos = if line_len <= MAX_WRAP_EXACT_LINE_BYTES {
                    self.buf
                        .copy_range_into(ls, le, &mut self.scratch_line_full);
                    let mut pos = ls;
                    let mut cur_sub = 0usize;
                    for_each_wrap_segment(&self.scratch_line_full, cols, |s, e, _| {
                        if cur_sub == target_sub {
                            if dir == MoveDir::Home {
                                pos = ls + s;
                            } else {
                                let last = prev_boundary_in_str(&self.scratch_line_full[..e], e);
                                pos = ls + last.max(s);
                            }
                        }
                        cur_sub += 1;
                    });
                    pos
                } else if dir == MoveDir::Home {
                    self.buf.line_vis_col_to_byte(line_idx, target_sub * cols)
                } else {
                    self.buf
                        .line_vis_col_to_byte(line_idx, (target_sub + 1) * cols - 1)
                };
                self.finish_move(new_pos, extend);
            }
            _ => self.move_cursor(dir, extend, page_lines),
        }
    }

    pub fn build_viewport_wrapped(
        &mut self,
        first_vis_row: usize,
        req_row_count: usize,
        wrap_cols: usize,
        include_guides: bool,
    ) -> ViewportSnapshot {
        let cols = wrap_cols.max(8);
        self.scratch_utf8.clear();
        self.scratch_lines.clear();
        self.scratch_tokens.clear();
        self.scratch_guides.clear();
        self.scratch_row_spans.clear();

        let total_rows = self.ensure_wrap_cache(cols);
        if total_rows == 0 || req_row_count == 0 || first_vis_row >= total_rows {
            return ViewportSnapshot {
                utf8_data: self.scratch_utf8.as_ptr(),
                utf8_len: 0,
                lines: self.scratch_lines.as_ptr(),
                line_count: 0,
                tokens: self.scratch_tokens.as_ptr(),
                token_count: 0,
                guides: self.scratch_guides.as_ptr(),
                guide_count: 0,
            };
        }

        let target_rows = req_row_count.min(total_rows - first_vis_row);
        let first_line = self
            .wrap_row_offsets
            .partition_point(|&r| r <= first_vis_row)
            .saturating_sub(1);
        let last_vis_row = first_vis_row + target_rows - 1;
        let last_line = self
            .wrap_row_offsets
            .partition_point(|&r| r <= last_vis_row)
            .saturating_sub(1)
            .min(self.buf.line_count().saturating_sub(1));

        let line_span = last_line - first_line + 1;
        self.scratch_guide_offs.clear();
        self.scratch_guide_offs.resize(line_span, (0, 0));
        if include_guides {
            let (cur_line_0, _) = self.buf.byte_to_line(self.cursor);
            self.indent_state.compute_viewport_guides(
                &self.buf,
                first_line,
                line_span,
                cur_line_0,
                &mut self.scratch_guide_offs,
                &mut self.scratch_guides,
            );
        }

        let (sel_s, sel_e) = self.selection_range();
        let has_sel = sel_s < sel_e;

        let mut ml_state = if self.syntax_enabled {
            self.syntax_state
                .state_before_line(&self.buf, self.lang, first_line)
        } else {
            0
        };

        let mut rows_emitted = 0usize;
        for line_i in 0..line_span {
            if rows_emitted >= target_rows {
                break;
            }
            let line_idx = first_line + line_i;
            let (line_start, line_end) = self.buf.line_byte_range(line_idx);
            let line_len = line_end - line_start;
            let line_first_row = self.wrap_row_offsets[line_idx];
            let line_next_row = self.wrap_row_offsets[line_idx + 1];
            let line_row_count = line_next_row.saturating_sub(line_first_row).max(1);
            let sub_start = first_vis_row.saturating_sub(line_first_row);
            let sub_end = (first_vis_row + target_rows - line_first_row).min(line_row_count);

            if line_len <= MAX_WRAP_EXACT_LINE_BYTES {
                self.buf
                    .copy_range_into(line_start, line_end, &mut self.scratch_line_full);
                self.scratch_prefix_tokens.clear();
                let next_ml = if self.syntax_enabled && self.lang != LangId::Plain {
                    tokenize_window(
                        true,
                        self.lang,
                        ml_state,
                        &self.scratch_line_full,
                        true,
                        &mut self.scratch_prefix_tokens,
                    )
                } else {
                    0
                };
                if self.syntax_enabled && self.lang.has_multiline_state() {
                    ml_state = next_ml;
                }

                let mut sub_idx = 0usize;
                for_each_wrap_segment(&self.scratch_line_full, cols, |seg_s, seg_e, start_vis| {
                    if sub_idx >= sub_start && sub_idx < sub_end && rows_emitted < target_rows {
                        let slice = &self.scratch_line_full[seg_s..seg_e];
                        let Ok(text_offset) = u32::try_from(self.scratch_utf8.len()) else {
                            sub_idx += 1;
                            return;
                        };
                        let Ok(text_len) = u32::try_from(slice.len()) else {
                            sub_idx += 1;
                            return;
                        };
                        if self.scratch_utf8.len().saturating_add(slice.len()) > u32::MAX as usize {
                            sub_idx += 1;
                            return;
                        }
                        self.scratch_utf8.push_str(slice);

                        let token_offset =
                            u32::try_from(self.scratch_tokens.len()).unwrap_or(u32::MAX);
                        for &tok in &self.scratch_prefix_tokens {
                            let ts = tok.rel_start as usize;
                            let te = ts.saturating_add(tok.rel_len as usize);
                            if te <= seg_s || ts >= seg_e {
                                continue;
                            }
                            let cs = ts.max(seg_s) - seg_s;
                            let ce = te.min(seg_e) - seg_s;
                            if ce > cs {
                                self.scratch_tokens.push(VisToken {
                                    rel_start: cs as u32,
                                    rel_len: (ce - cs) as u32,
                                    kind: tok.kind,
                                    _pad: [0; 3],
                                });
                            }
                        }
                        let token_count = u32::try_from(self.scratch_tokens.len())
                            .unwrap_or(u32::MAX)
                            .saturating_sub(token_offset);

                        let slice_abs_s = line_start + seg_s;
                        let slice_abs_e = line_start + seg_e;
                        let is_last_sub = sub_idx + 1 == line_row_count;
                        let mut line_has_sel = 0u8;
                        let mut sel_rel_start = 0u32;
                        let mut sel_rel_end = 0u32;
                        let mut eol_selected = 0u8;

                        if has_sel && sel_e > line_start && sel_s <= line_end {
                            let ov_s = sel_s.max(slice_abs_s);
                            let ov_e = sel_e.min(slice_abs_e);
                            if ov_e > ov_s {
                                line_has_sel = 1;
                                sel_rel_start =
                                    u32::try_from(ov_s - slice_abs_s).unwrap_or(u32::MAX);
                                sel_rel_end = u32::try_from(ov_e - slice_abs_s).unwrap_or(u32::MAX);
                            }
                            if is_last_sub && sel_s <= line_end && sel_e > line_end {
                                line_has_sel = 1;
                                eol_selected = 1;
                            }
                        }

                        let (guide_offset, guide_count) = if sub_idx == 0 {
                            self.scratch_guide_offs[line_i]
                        } else {
                            (0, 0)
                        };
                        let row_end_vis = start_vis + str_vis_width(slice, start_vis);

                        self.scratch_row_spans.push((slice_abs_s, slice_abs_e));
                        self.scratch_lines.push(VisLine {
                            line_idx,
                            text_offset,
                            text_len,
                            start_vis_col: start_vis,
                            line_total_vis_cols: row_end_vis,
                            token_offset,
                            token_count,
                            guide_offset,
                            guide_count,
                            sel_rel_start,
                            sel_rel_end,
                            has_selection: line_has_sel,
                            sel_before_slice: 0,
                            eol_selected,
                            is_wrap_cont: if sub_idx > 0 { 1 } else { 0 },
                        });
                        rows_emitted += 1;
                    }
                    sub_idx += 1;
                });
            } else {
                for sub_idx in sub_start..sub_end {
                    if rows_emitted >= target_rows {
                        break;
                    }
                    let win = self.buf.extract_line_window(
                        line_idx,
                        sub_idx * cols,
                        cols,
                        &mut self.scratch_slice,
                    );
                    let Ok(text_offset) = u32::try_from(self.scratch_utf8.len()) else {
                        break;
                    };
                    let Ok(text_len) = u32::try_from(self.scratch_slice.len()) else {
                        break;
                    };
                    if self
                        .scratch_utf8
                        .len()
                        .saturating_add(self.scratch_slice.len())
                        > u32::MAX as usize
                    {
                        break;
                    }
                    self.scratch_utf8.push_str(&self.scratch_slice);

                    let token_offset = u32::try_from(self.scratch_tokens.len()).unwrap_or(u32::MAX);
                    let _ = tokenize_window(
                        self.syntax_enabled,
                        self.lang,
                        ml_state,
                        &self.scratch_slice,
                        sub_idx == 0,
                        &mut self.scratch_tokens,
                    );
                    let token_count = u32::try_from(self.scratch_tokens.len())
                        .unwrap_or(u32::MAX)
                        .saturating_sub(token_offset);

                    let slice_abs_s = line_start + win.slice_start_byte_in_line;
                    let slice_abs_e = line_start + win.slice_end_byte_in_line;
                    let is_last_sub = sub_idx + 1 == line_row_count;
                    let mut line_has_sel = 0u8;
                    let mut sel_rel_start = 0u32;
                    let mut sel_rel_end = 0u32;
                    let mut eol_selected = 0u8;

                    if has_sel && sel_e > line_start && sel_s <= line_end {
                        let ov_s = sel_s.max(slice_abs_s);
                        let ov_e = sel_e.min(slice_abs_e);
                        if ov_e > ov_s {
                            line_has_sel = 1;
                            sel_rel_start = u32::try_from(ov_s - slice_abs_s).unwrap_or(u32::MAX);
                            sel_rel_end = u32::try_from(ov_e - slice_abs_s).unwrap_or(u32::MAX);
                        }
                        if is_last_sub && sel_s <= line_end && sel_e > line_end {
                            line_has_sel = 1;
                            eol_selected = 1;
                        }
                    }

                    let (guide_offset, guide_count) = if sub_idx == 0 {
                        self.scratch_guide_offs[line_i]
                    } else {
                        (0, 0)
                    };

                    self.scratch_row_spans.push((slice_abs_s, slice_abs_e));
                    self.scratch_lines.push(VisLine {
                        line_idx,
                        text_offset,
                        text_len,
                        start_vis_col: win.start_vis_col,
                        line_total_vis_cols: win.start_vis_col
                            + str_vis_width(&self.scratch_slice, win.start_vis_col),
                        token_offset,
                        token_count,
                        guide_offset,
                        guide_count,
                        sel_rel_start,
                        sel_rel_end,
                        has_selection: line_has_sel,
                        sel_before_slice: 0,
                        eol_selected,
                        is_wrap_cont: if sub_idx > 0 { 1 } else { 0 },
                    });
                    rows_emitted += 1;
                }
            }
        }

        ViewportSnapshot {
            utf8_data: self.scratch_utf8.as_ptr(),
            utf8_len: self.scratch_utf8.len(),
            lines: self.scratch_lines.as_ptr(),
            line_count: self.scratch_lines.len(),
            tokens: self.scratch_tokens.as_ptr(),
            token_count: self.scratch_tokens.len(),
            guides: self.scratch_guides.as_ptr(),
            guide_count: self.scratch_guides.len(),
        }
    }

    pub fn collect_viewport_matches(&mut self, query: &str, case_sensitive: bool) -> &[VisMatch] {
        self.scratch_matches.clear();
        if query.is_empty()
            || query.contains('\n')
            || self.scratch_lines.is_empty()
            || self.scratch_row_spans.len() != self.scratch_lines.len()
        {
            return &self.scratch_matches;
        }

        let is_ascii = query.is_ascii();
        let query_lower = if case_sensitive {
            String::new()
        } else {
            let q = search::fold_str_lower(query);
            if q.is_empty() {
                return &self.scratch_matches;
            }
            q
        };

        let (sel_s, sel_e) = self.selection_range();
        let q_pad = query.len().saturating_mul(4).saturating_add(8);
        let mut cached_line: Option<usize> = None;
        let mut cached_line_abs_base = 0usize;

        for row_i in 0..self.scratch_lines.len() {
            let ln = self.scratch_lines[row_i];
            let (row_abs_s, row_abs_e) = self.scratch_row_spans[row_i];
            if row_abs_e <= row_abs_s {
                continue;
            }
            let (ls, le) = self.buf.line_byte_range(ln.line_idx);
            let line_len = le - ls;
            if line_len <= MAX_WRAP_EXACT_LINE_BYTES {
                if cached_line != Some(ln.line_idx) {
                    self.buf
                        .copy_range_into(ls, le, &mut self.scratch_line_full);
                    search::find_all_in_slice_prepared(
                        &self.scratch_line_full,
                        query,
                        &query_lower,
                        is_ascii,
                        case_sensitive,
                        &mut self.scratch_match_offs,
                    );
                    cached_line = Some(ln.line_idx);
                    cached_line_abs_base = ls;
                }
            } else {
                let scan_s = self
                    .buf
                    .clamp_char_boundary(row_abs_s.saturating_sub(q_pad).max(ls));
                let scan_e = self
                    .buf
                    .clamp_char_boundary(row_abs_e.saturating_add(q_pad).min(le));
                self.buf
                    .copy_range_into(scan_s, scan_e, &mut self.scratch_line_full);
                search::find_all_in_slice_prepared(
                    &self.scratch_line_full,
                    query,
                    &query_lower,
                    is_ascii,
                    case_sensitive,
                    &mut self.scratch_match_offs,
                );
                cached_line = None;
                cached_line_abs_base = scan_s;
            }

            let Some(row_text) = self
                .scratch_utf8
                .get(ln.text_offset as usize..(ln.text_offset + ln.text_len) as usize)
            else {
                continue;
            };

            for &(rel_ms, rel_me) in &self.scratch_match_offs {
                let abs_ms = cached_line_abs_base + rel_ms;
                let abs_me = cached_line_abs_base + rel_me;
                if abs_me <= row_abs_s || abs_ms >= row_abs_e {
                    continue;
                }
                let ov_s = abs_ms.max(row_abs_s);
                let ov_e = abs_me.min(row_abs_e);
                if ov_e <= ov_s {
                    continue;
                }
                let r0 = ov_s - row_abs_s;
                let r1 = ov_e - row_abs_s;
                let (Some(pre), Some(mid)) = (row_text.get(..r0), row_text.get(r0..r1)) else {
                    continue;
                };
                let c0 = ln.start_vis_col + str_vis_width(pre, ln.start_vis_col);
                let c1 = c0 + str_vis_width(mid, c0);
                if c1 > c0 {
                    let is_active = if abs_ms == sel_s && abs_me == sel_e {
                        1
                    } else {
                        0
                    };
                    self.scratch_matches.push(VisMatch {
                        vis_row_idx: row_i as u32,
                        start_vis_col: c0 as u32,
                        end_vis_col: c1 as u32,
                        is_active,
                        _pad: [0; 3],
                    });
                }
            }
        }

        &self.scratch_matches
    }

    pub fn matching_brackets(&self) -> Option<(usize, usize)> {
        if self.has_selection() || self.buf.byte_len() == 0 {
            return None;
        }
        let probe = if let Some(b) = self.buf.byte_at(self.cursor) {
            if let Some((partner, forward)) = bracket_partner(b) {
                Some((self.cursor, b, partner, forward))
            } else if self.cursor > 0 {
                self.buf.byte_at(self.cursor - 1).and_then(|pb| {
                    bracket_partner(pb).map(|(p, fwd)| (self.cursor - 1, pb, p, fwd))
                })
            } else {
                None
            }
        } else if self.cursor > 0 {
            self.buf
                .byte_at(self.cursor - 1)
                .and_then(|pb| bracket_partner(pb).map(|(p, fwd)| (self.cursor - 1, pb, p, fwd)))
        } else {
            None
        };

        let (start_pos, open_b, partner_b, forward) = probe?;
        let pages = self.buf.pages();
        if pages.is_empty() {
            return None;
        }

        if forward {
            let mut abs_pos = start_pos + 1;
            if abs_pos >= self.buf.byte_len() {
                return None;
            }
            let (mut p_idx, mut local) = self.buf.locate_byte(abs_pos);
            let mut depth = 1usize;
            let mut scanned = 0usize;
            while p_idx < pages.len() && scanned < MAX_BRACKET_SCAN_BYTES {
                let bytes = pages[p_idx].buf.as_bytes();
                while local < bytes.len() && scanned < MAX_BRACKET_SCAN_BYTES {
                    let b = bytes[local];
                    if b == open_b {
                        depth += 1;
                    } else if b == partner_b {
                        depth -= 1;
                        if depth == 0 {
                            return Some((start_pos, abs_pos));
                        }
                    }
                    local += 1;
                    abs_pos += 1;
                    scanned += 1;
                }
                p_idx += 1;
                local = 0;
            }
            None
        } else {
            if start_pos == 0 {
                return None;
            }
            let (mut p_idx, mut local) = self.buf.locate_byte(start_pos);
            let mut abs_pos = start_pos;
            let mut depth = 1usize;
            let mut scanned = 0usize;
            loop {
                if local == 0 {
                    if p_idx == 0 {
                        break;
                    }
                    p_idx -= 1;
                    local = pages[p_idx].buf.len();
                }
                let bytes = pages[p_idx].buf.as_bytes();
                while local > 0 && scanned < MAX_BRACKET_SCAN_BYTES {
                    local -= 1;
                    abs_pos -= 1;
                    scanned += 1;
                    let b = bytes[local];
                    if b == open_b {
                        depth += 1;
                    } else if b == partner_b {
                        depth -= 1;
                        if depth == 0 {
                            return Some((start_pos, abs_pos));
                        }
                    }
                }
                if scanned >= MAX_BRACKET_SCAN_BYTES || (p_idx == 0 && local == 0) {
                    break;
                }
            }
            None
        }
    }

    pub fn viewport_matching_brackets(&self) -> ([VisBracket; 2], usize) {
        let mut out = [VisBracket::default(), VisBracket::default()];
        let Some((pos_a, pos_b)) = self.matching_brackets() else {
            return (out, 0);
        };
        if self.scratch_row_spans.len() != self.scratch_lines.len() {
            return (out, 0);
        }
        let mut count = 0usize;
        for target in [pos_a, pos_b] {
            for (row_i, &(abs_s, abs_e)) in self.scratch_row_spans.iter().enumerate() {
                if target >= abs_s && target < abs_e {
                    let ln = self.scratch_lines[row_i];
                    let rel = target - abs_s;
                    if let Some(row_text) = self
                        .scratch_utf8
                        .get(ln.text_offset as usize..(ln.text_offset + ln.text_len) as usize)
                    {
                        if let Some(pre) = row_text.get(..rel) {
                            let vis_col = ln.start_vis_col + str_vis_width(pre, ln.start_vis_col);
                            out[count] = VisBracket {
                                vis_row_idx: row_i as u32,
                                vis_col: vis_col as u32,
                            };
                            count += 1;
                        }
                    }
                    break;
                }
            }
            if count >= 2 {
                break;
            }
        }
        (out, count)
    }
}
