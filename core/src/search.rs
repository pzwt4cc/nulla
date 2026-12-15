#![forbid(unsafe_code)]

use crate::buffer::PagedBuffer;

pub(crate) fn fold_str_lower(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for ch in s.chars() {
        for lc in ch.to_lowercase() {
            out.push(lc);
        }
    }
    out
}

fn match_at_char_ci(hay: &str, needle_lower: &str) -> Option<usize> {
    let mut n_chars = needle_lower.chars();
    let mut consumed = 0usize;
    let mut h_iter = hay.chars();

    loop {
        let mut n_peek = n_chars.clone();
        if n_peek.next().is_none() {
            return Some(consumed);
        }
        let hc = h_iter.next()?;
        for lc in hc.to_lowercase() {
            let nc = n_chars.next()?;
            if lc != nc {
                return None;
            }
        }
        consumed += hc.len_utf8();
    }
}

fn find_first_in_str_ci(
    hay: &str,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
) -> Option<(usize, usize)> {
    if query.is_empty() || hay.is_empty() {
        return None;
    }
    if is_ascii {
        let hb = hay.as_bytes();
        let qb = query_lower.as_bytes();
        if hb.len() < qb.len() {
            return None;
        }
        let first_q = qb[0];
        let limit = hb.len() - qb.len();
        let mut i = 0usize;
        while i <= limit {
            if hb[i].to_ascii_lowercase() == first_q {
                let mut ok = true;
                for j in 1..qb.len() {
                    if hb[i + j].to_ascii_lowercase() != qb[j] {
                        ok = false;
                        break;
                    }
                }
                if ok {
                    return Some((i, qb.len()));
                }
            }
            i += 1;
        }
        None
    } else {
        let first_q = query_lower.chars().next()?;
        for (idx, ch) in hay.char_indices() {
            if ch.to_lowercase().next() == Some(first_q) {
                if let Some(m_len) = match_at_char_ci(&hay[idx..], query_lower) {
                    return Some((idx, m_len));
                }
            }
        }
        None
    }
}

fn find_last_in_str_ci(
    hay: &str,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
) -> Option<(usize, usize)> {
    if query.is_empty() || hay.is_empty() {
        return None;
    }
    if is_ascii {
        let hb = hay.as_bytes();
        let qb = query_lower.as_bytes();
        if hb.len() < qb.len() {
            return None;
        }
        let first_q = qb[0];
        let mut i = hb.len() - qb.len();
        loop {
            if hb[i].to_ascii_lowercase() == first_q {
                let mut ok = true;
                for j in 1..qb.len() {
                    if hb[i + j].to_ascii_lowercase() != qb[j] {
                        ok = false;
                        break;
                    }
                }
                if ok {
                    return Some((i, qb.len()));
                }
            }
            if i == 0 {
                break;
            }
            i -= 1;
        }
        None
    } else {
        let first_q = query_lower.chars().next()?;
        for (idx, ch) in hay.char_indices().rev() {
            if ch.to_lowercase().next() == Some(first_q) {
                if let Some(m_len) = match_at_char_ci(&hay[idx..], query_lower) {
                    return Some((idx, m_len));
                }
            }
        }
        None
    }
}

#[inline]
fn find_first_in_str(
    hay: &str,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    if case_sensitive {
        if query.is_empty() || hay.len() < query.len() {
            return None;
        }
        hay.find(query).map(|idx| (idx, query.len()))
    } else {
        find_first_in_str_ci(hay, query, query_lower, is_ascii)
    }
}

#[inline]
fn find_last_in_str(
    hay: &str,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    if case_sensitive {
        if query.is_empty() || hay.len() < query.len() {
            return None;
        }
        hay.rfind(query).map(|idx| (idx, query.len()))
    } else {
        find_last_in_str_ci(hay, query, query_lower, is_ascii)
    }
}

pub fn find_all_in_slice_prepared(
    hay: &str,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
    case_sensitive: bool,
    out: &mut Vec<(usize, usize)>,
) {
    out.clear();
    if query.is_empty() || hay.is_empty() {
        return;
    }
    if case_sensitive {
        let mut pos = 0usize;
        while pos + query.len() <= hay.len() {
            let Some(rel) = hay[pos..].find(query) else {
                break;
            };
            let s = pos + rel;
            let e = s + query.len();
            out.push((s, e));
            pos = e;
        }
    } else {
        if query_lower.is_empty() {
            return;
        }
        let mut pos = 0usize;
        while pos < hay.len() {
            let Some((rel, m_len)) =
                find_first_in_str_ci(&hay[pos..], query, query_lower, is_ascii)
            else {
                break;
            };
            let s = pos + rel;
            let step = if m_len > 0 {
                m_len
            } else {
                hay[s..].chars().next().map_or(1, char::len_utf8)
            };
            out.push((s, s + m_len));
            pos = s + step;
        }
    }
}

pub fn find_all_in_slice(
    hay: &str,
    query: &str,
    case_sensitive: bool,
    out: &mut Vec<(usize, usize)>,
) {
    if case_sensitive {
        find_all_in_slice_prepared(hay, query, "", true, true, out);
    } else {
        let query_lower = fold_str_lower(query);
        find_all_in_slice_prepared(hay, query, &query_lower, query.is_ascii(), false, out);
    }
}

fn find_forward_range(
    buf: &PagedBuffer,
    start_byte: usize,
    end_byte: usize,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    let s = buf.clamp_char_boundary(start_byte);
    let e = buf.clamp_char_boundary(end_byte);
    if s >= e || query.is_empty() || buf.pages().is_empty() {
        return None;
    }

    let q_chars = if case_sensitive {
        query.chars().count()
    } else {
        query_lower.chars().count()
    };
    let max_match_bytes = if case_sensitive {
        query.len()
    } else if is_ascii {
        query_lower.len()
    } else {
        q_chars.saturating_mul(4).max(4)
    };
    let overlap_cap = max_match_bytes.saturating_sub(1);

    let (mut p_idx, mut local) = buf.locate_byte(s);
    let mut rem = e - s;
    let mut abs_pos = s;
    let mut tail = String::new();
    let mut tail_abs_start = s;
    let mut window = String::new();

    while rem > 0 && p_idx < buf.pages().len() {
        let p = &buf.pages()[p_idx];
        let avail = p.buf.len() - local;
        let take = avail.min(rem);
        let seg = &p.buf[local..local + take];

        if !tail.is_empty() {
            window.clear();
            window.push_str(&tail);
            let head_take = seg
                .char_indices()
                .nth(q_chars)
                .map(|(i, _)| i)
                .unwrap_or(seg.len());
            window.push_str(&seg[..head_take]);
            if let Some((m_off, m_len)) =
                find_first_in_str(&window, query, query_lower, is_ascii, case_sensitive)
            {
                if m_off < tail.len() {
                    let abs_m = tail_abs_start + m_off;
                    if abs_m + m_len <= e {
                        return Some((abs_m, abs_m + m_len));
                    }
                }
            }
        }

        if let Some((m_off, m_len)) =
            find_first_in_str(seg, query, query_lower, is_ascii, case_sensitive)
        {
            let abs_m = abs_pos + m_off;
            if abs_m + m_len <= e {
                return Some((abs_m, abs_m + m_len));
            }
        }

        if overlap_cap > 0 {
            let combined_len = tail.len() + seg.len();
            if combined_len <= overlap_cap {
                if tail.is_empty() {
                    tail_abs_start = abs_pos;
                }
                tail.push_str(seg);
            } else if seg.len() >= overlap_cap {
                let mut cut = seg.len() - overlap_cap;
                while cut < seg.len() && !seg.is_char_boundary(cut) {
                    cut += 1;
                }
                tail.clear();
                tail.push_str(&seg[cut..]);
                tail_abs_start = abs_pos + cut;
            } else {
                tail.push_str(seg);
                let mut cut = tail.len() - overlap_cap;
                while cut < tail.len() && !tail.is_char_boundary(cut) {
                    cut += 1;
                }
                tail.drain(..cut);
                tail_abs_start += cut;
            }
        }

        abs_pos += take;
        rem -= take;
        p_idx += 1;
        local = 0;
    }

    None
}

fn find_backward_range(
    buf: &PagedBuffer,
    start_byte: usize,
    end_byte: usize,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    let s = buf.clamp_char_boundary(start_byte);
    let e = buf.clamp_char_boundary(end_byte);
    if s >= e || query.is_empty() || buf.pages().is_empty() {
        return None;
    }

    let q_chars = if case_sensitive {
        query.chars().count()
    } else {
        query_lower.chars().count()
    };
    let max_match_bytes = if case_sensitive {
        query.len()
    } else if is_ascii {
        query_lower.len()
    } else {
        q_chars.saturating_mul(4).max(4)
    };
    let overlap_cap = max_match_bytes.saturating_sub(1);

    let (sp, sl) = buf.locate_byte(s);
    let (ep, el) = buf.locate_byte(e);

    if sp == ep {
        let seg = &buf.pages()[sp].buf[sl..el];
        return find_last_in_str(seg, query, query_lower, is_ascii, case_sensitive)
            .map(|(off, len)| (s + off, s + off + len));
    }

    let mut cur_p = ep;
    let mut cur_end_abs = e;
    let mut head_next = String::new();
    let mut window = String::new();

    loop {
        let seg_start_local = if cur_p == sp { sl } else { 0 };
        let seg_end_local = if cur_p == ep {
            el
        } else {
            buf.pages()[cur_p].buf.len()
        };
        let seg = &buf.pages()[cur_p].buf[seg_start_local..seg_end_local];
        let seg_start_abs = cur_end_abs - seg.len();

        let mut best: Option<(usize, usize)> = None;

        if !head_next.is_empty() && overlap_cap > 0 && !seg.is_empty() {
            let mut tail_cut = seg.len().saturating_sub(overlap_cap);
            while tail_cut < seg.len() && !seg.is_char_boundary(tail_cut) {
                tail_cut += 1;
            }
            window.clear();
            window.push_str(&seg[tail_cut..]);
            window.push_str(&head_next);
            if let Some((m_off, m_len)) =
                find_last_in_str(&window, query, query_lower, is_ascii, case_sensitive)
            {
                let abs_m = seg_start_abs + tail_cut + m_off;
                if abs_m >= s && abs_m + m_len <= e {
                    best = Some((abs_m, abs_m + m_len));
                }
            }
        }

        if best.is_none() {
            if let Some((m_off, m_len)) =
                find_last_in_str(seg, query, query_lower, is_ascii, case_sensitive)
            {
                let abs_m = seg_start_abs + m_off;
                if abs_m >= s && abs_m + m_len <= e {
                    best = Some((abs_m, abs_m + m_len));
                }
            }
        }

        if best.is_some() {
            return best;
        }

        if overlap_cap > 0 && !seg.is_empty() {
            let mut combined = String::with_capacity(seg.len().min(overlap_cap) + head_next.len());
            let take = seg
                .char_indices()
                .nth(q_chars)
                .map(|(i, _)| i)
                .unwrap_or(seg.len());
            combined.push_str(&seg[..take]);
            if combined.len() < overlap_cap && !head_next.is_empty() {
                let rem_cap = overlap_cap - combined.len();
                let mut cut = rem_cap.min(head_next.len());
                while cut > 0 && !head_next.is_char_boundary(cut) {
                    cut -= 1;
                }
                combined.push_str(&head_next[..cut]);
            }
            head_next = combined;
        }

        if cur_p == sp || cur_p == 0 {
            break;
        }
        cur_end_abs = seg_start_abs;
        cur_p -= 1;
    }

    None
}

pub fn find_text(
    buf: &PagedBuffer,
    query: &str,
    from_byte: usize,
    forward: bool,
    wrap: bool,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    if query.is_empty() || buf.byte_len() == 0 {
        return None;
    }
    let is_ascii = query.is_ascii();
    let query_lower = if case_sensitive {
        String::new()
    } else {
        let q = fold_str_lower(query);
        if q.is_empty() {
            return None;
        }
        q
    };

    let origin = buf.clamp_char_boundary(from_byte);
    if forward {
        if let Some(hit) = find_forward_range(
            buf,
            origin,
            buf.byte_len(),
            query,
            &query_lower,
            is_ascii,
            case_sensitive,
        ) {
            return Some(hit);
        }
        if wrap && origin > 0 {
            let wrap_end = (origin + query.len().saturating_mul(4)).min(buf.byte_len());
            return find_forward_range(
                buf,
                0,
                wrap_end,
                query,
                &query_lower,
                is_ascii,
                case_sensitive,
            );
        }
        None
    } else {
        if origin > 0 {
            if let Some(hit) = find_backward_range(
                buf,
                0,
                origin,
                query,
                &query_lower,
                is_ascii,
                case_sensitive,
            ) {
                return Some(hit);
            }
        }
        if wrap && origin < buf.byte_len() {
            let wrap_start = origin.saturating_sub(query.len().saturating_mul(4));
            return find_backward_range(
                buf,
                wrap_start,
                buf.byte_len(),
                query,
                &query_lower,
                is_ascii,
                case_sensitive,
            );
        }
        None
    }
}

pub fn matches_exact(
    buf: &PagedBuffer,
    start_byte: usize,
    end_byte: usize,
    query: &str,
    case_sensitive: bool,
) -> bool {
    if query.is_empty() || end_byte <= start_byte {
        return false;
    }
    if case_sensitive {
        if end_byte - start_byte != query.len() {
            return false;
        }
        return buf.slice_to_string(start_byte, end_byte) == query;
    }
    if end_byte - start_byte > query.len().saturating_mul(4) + 4 {
        return false;
    }
    let sel = buf.slice_to_string(start_byte, end_byte);
    let q_lower = fold_str_lower(query);
    match_at_char_ci(&sel, &q_lower) == Some(sel.len())
}

fn for_each_match_forward<F>(
    buf: &PagedBuffer,
    query: &str,
    query_lower: &str,
    is_ascii: bool,
    case_sensitive: bool,
    mut on_match: F,
) where
    F: FnMut(usize, usize) -> bool,
{
    if query.is_empty() || buf.pages().is_empty() {
        return;
    }

    let q_chars = if case_sensitive {
        query.chars().count()
    } else {
        query_lower.chars().count()
    };
    let max_match_bytes = if case_sensitive {
        query.len()
    } else if is_ascii {
        query_lower.len()
    } else {
        q_chars.saturating_mul(4).max(4)
    };
    let overlap_cap = max_match_bytes.saturating_sub(1);

    let mut abs_pos = 0usize;
    let mut min_allowed_abs = 0usize;
    let mut tail = String::new();
    let mut tail_abs_start = 0usize;
    let mut window = String::new();

    for page in buf.pages() {
        let seg = page.buf.as_str();
        let seg_end_abs = abs_pos + seg.len();

        if min_allowed_abs >= seg_end_abs {
            tail.clear();
            abs_pos = seg_end_abs;
            continue;
        }

        if !tail.is_empty() {
            window.clear();
            window.push_str(&tail);
            let head_take = seg
                .char_indices()
                .nth(q_chars)
                .map(|(i, _)| i)
                .unwrap_or(seg.len());
            window.push_str(&seg[..head_take]);

            let mut w_off = min_allowed_abs.saturating_sub(tail_abs_start);
            while w_off < tail.len() {
                let Some((rel_off, m_len)) = find_first_in_str(
                    &window[w_off..],
                    query,
                    query_lower,
                    is_ascii,
                    case_sensitive,
                ) else {
                    break;
                };
                let abs_m_off = w_off + rel_off;
                if abs_m_off >= tail.len() {
                    break;
                }
                let ms = tail_abs_start + abs_m_off;
                let step = if m_len > 0 {
                    m_len
                } else {
                    window[abs_m_off..].chars().next().map_or(1, char::len_utf8)
                };
                let me = ms + m_len;
                min_allowed_abs = ms + step;
                if !on_match(ms, me) {
                    return;
                }
                w_off = abs_m_off + step;
            }
        }

        let mut seg_pos = min_allowed_abs.saturating_sub(abs_pos);
        while seg_pos < seg.len() {
            let Some((rel_off, m_len)) = find_first_in_str(
                &seg[seg_pos..],
                query,
                query_lower,
                is_ascii,
                case_sensitive,
            ) else {
                break;
            };
            let local_m = seg_pos + rel_off;
            let ms = abs_pos + local_m;
            let step = if m_len > 0 {
                m_len
            } else {
                seg[local_m..].chars().next().map_or(1, char::len_utf8)
            };
            let me = ms + m_len;
            min_allowed_abs = ms + step;
            if !on_match(ms, me) {
                return;
            }
            seg_pos = local_m + step;
        }

        if overlap_cap > 0 {
            let rem_start = seg_pos.min(seg.len());
            let rem_seg = &seg[rem_start..];
            let rem_abs = abs_pos + rem_start;
            if rem_start > 0 {
                tail.clear();
            }
            if !rem_seg.is_empty() {
                if tail.len() + rem_seg.len() <= overlap_cap {
                    if tail.is_empty() {
                        tail_abs_start = rem_abs;
                    }
                    tail.push_str(rem_seg);
                } else if rem_seg.len() >= overlap_cap {
                    let mut cut = rem_seg.len() - overlap_cap;
                    while cut < rem_seg.len() && !rem_seg.is_char_boundary(cut) {
                        cut += 1;
                    }
                    tail.clear();
                    tail.push_str(&rem_seg[cut..]);
                    tail_abs_start = rem_abs + cut;
                } else {
                    tail.push_str(rem_seg);
                    let mut cut = tail.len() - overlap_cap;
                    while cut < tail.len() && !tail.is_char_boundary(cut) {
                        cut += 1;
                    }
                    tail.drain(..cut);
                    tail_abs_start += cut;
                }
            }
        }

        abs_pos = seg_end_abs;
    }
}

pub fn match_stats(
    buf: &PagedBuffer,
    query: &str,
    sel_start: usize,
    sel_end: usize,
    max_cap: usize,
    case_sensitive: bool,
) -> (usize, usize) {
    if query.is_empty() || buf.byte_len() == 0 {
        return (0, 0);
    }
    let is_ascii = query.is_ascii();
    let query_lower = if case_sensitive {
        String::new()
    } else {
        let q = fold_str_lower(query);
        if q.is_empty() {
            return (0, 0);
        }
        q
    };

    let s_min = sel_start.min(sel_end);
    let s_max = sel_start.max(sel_end);
    let mut total = 0usize;
    let mut current = 0usize;

    for_each_match_forward(
        buf,
        query,
        &query_lower,
        is_ascii,
        case_sensitive,
        |ms, me| {
            total += 1;
            if ms == s_min && me == s_max {
                current = total;
            }
            !(total >= max_cap && me > s_max)
        },
    );

    (current, total)
}

pub fn build_replace_all(
    buf: &PagedBuffer,
    query: &str,
    replacement: &str,
    case_sensitive: bool,
) -> Option<(String, usize)> {
    if query.is_empty() || buf.byte_len() == 0 {
        return None;
    }
    let is_ascii = query.is_ascii();
    let query_lower = if case_sensitive {
        String::new()
    } else {
        let q = fold_str_lower(query);
        if q.is_empty() {
            return None;
        }
        q
    };

    let mut out = String::new();
    let mut scratch = String::new();
    let mut count = 0usize;
    let mut last = 0usize;

    for_each_match_forward(
        buf,
        query,
        &query_lower,
        is_ascii,
        case_sensitive,
        |ms, me| {
            if count == 0 {
                out.reserve(buf.byte_len());
            }
            if ms > last {
                buf.copy_range_into(last, ms, &mut scratch);
                out.push_str(&scratch);
            }
            out.push_str(replacement);
            count += 1;
            last = if me > ms {
                me
            } else {
                buf.next_char_boundary(ms)
            };
            true
        },
    );

    if count == 0 {
        return None;
    }

    if last < buf.byte_len() {
        buf.copy_range_into(last, buf.byte_len(), &mut scratch);
        out.push_str(&scratch);
    }

    Some((out, count))
}
