/* مسار التوصيل — دوال مساعدة نقية (تعمل في المتصفح وفي Node للاختبار) */
(function (root) {
  'use strict';
  const R = 6371000;
  const rad = (d) => (d * Math.PI) / 180;
  const deg = (r) => (r * 180) / Math.PI;
  const U = {};

  U.esc = (s) =>
    String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  // المسافة بالمتر بين نقطتين {lat,lng}
  U.hav = (a, b) => {
    const dLat = rad(b.lat - a.lat);
    const dLng = rad(b.lng - a.lng);
    const s = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
    return 2 * R * Math.asin(Math.min(1, Math.sqrt(s)));
  };

  // الاتجاه (0-360) من a إلى b
  U.bearing = (a, b) => {
    const y = Math.sin(rad(b.lng - a.lng)) * Math.cos(rad(b.lat));
    const x =
      Math.cos(rad(a.lat)) * Math.sin(rad(b.lat)) -
      Math.sin(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.cos(rad(b.lng - a.lng));
    return (deg(Math.atan2(y, x)) + 360) % 360;
  };

  // أقصر فرق بين زاويتين (-180..180)
  U.angleDiff = (a, b) => ((((b - a) % 360) + 540) % 360) - 180;

  U.sum = (m) => Object.values(m || {}).reduce((a, b) => a + (+b || 0), 0);

  // الحجم النسبي لمجموعة سلع {pid: qty}
  U.vol = (m, products) => {
    let v = 0;
    for (const k in m || {}) {
      const p = (products || []).find((x) => x.id === k);
      v += (+m[k] || 0) * (p && +p.vol > 0 ? +p.vol : 1);
    }
    return v;
  };

  // مربع حول نقطة (نصف الضلع بالمتر) كحلقة GeoJSON
  U.square = (lat, lng, half) => {
    const dLat = half / 111320;
    const dLng = half / (111320 * Math.max(0.05, Math.cos(rad(lat))));
    return [
      [lng - dLng, lat - dLat],
      [lng + dLng, lat - dLat],
      [lng + dLng, lat + dLat],
      [lng - dLng, lat + dLat],
      [lng - dLng, lat - dLat],
    ];
  };

  // استخراج إحداثيات من نص أو رابط خرائط
  U.parseCoords = (text) => {
    if (!text) return null;
    let t = String(text).trim();
    try {
      t = decodeURIComponent(t);
    } catch (e) {
      /* نتجاهل الترميز المعطوب */
    }
    const num = '(-?\\d{1,3}(?:\\.\\d+)?)';
    const pats = [
      new RegExp('!3d' + num + '!4d' + num),
      new RegExp('@' + num + ',' + num),
      new RegExp('[?&](?:q|ll|query|destination|center)=' + num + '[,\\s+]+' + num),
      new RegExp('(-?\\d{1,3}\\.\\d+)\\s*[,;\\s]\\s*(-?\\d{1,3}\\.\\d+)'),
    ];
    for (const p of pats) {
      const m = t.match(p);
      if (m) {
        const lat = +m[1];
        const lng = +m[2];
        if (Math.abs(lat) <= 90 && Math.abs(lng) <= 180) return { lat, lng };
      }
    }
    return null;
  };

  // ترتيب المحطات: الأقرب فالأقرب ثم تحسين 2-opt. يعيد مصفوفة معرّفات.
  U.orderStops = (start, stops) => {
    const left = stops.slice();
    const out = [];
    let cur = start;
    while (left.length) {
      let bi = 0;
      let bd = Infinity;
      for (let i = 0; i < left.length; i++) {
        const d = U.hav(cur, left[i]);
        if (d < bd) {
          bd = d;
          bi = i;
        }
      }
      cur = left.splice(bi, 1)[0];
      out.push(cur);
    }
    let improved = true;
    let guard = 0;
    while (improved && guard++ < 60) {
      improved = false;
      for (let i = 0; i < out.length - 1; i++) {
        for (let j = i + 1; j < out.length; j++) {
          const prev = i === 0 ? start : out[i - 1];
          const a = out[i];
          const b = out[j];
          const next = out[j + 1];
          const before = U.hav(prev, a) + (next ? U.hav(b, next) : 0);
          const after = U.hav(prev, b) + (next ? U.hav(a, next) : 0);
          if (after < before - 1e-6) {
            const seg = out.slice(i, j + 1).reverse();
            out.splice(i, j - i + 1, ...seg);
            improved = true;
          }
        }
      }
    }
    return out.map((s) => s.id);
  };

  U.fmtDist = (m) => (m == null || isNaN(m) ? '—' : m < 1000 ? Math.round(m) + ' م' : (m / 1000).toFixed(m < 10000 ? 1 : 0) + ' كم');

  U.fmtDur = (s) => {
    if (s == null || isNaN(s)) return '—';
    const m = Math.round(s / 60);
    if (m < 1) return 'أقل من دقيقة';
    if (m < 60) return m + ' د';
    return Math.floor(m / 60) + ' س ' + (m % 60 ? (m % 60) + ' د' : '');
  };

  U.dateStr = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');

  U.timeStr = (ts) => {
    const d = new Date(ts);
    return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
  };

  U.toCSV = (rows) =>
    '﻿' +
    rows
      .map((r) =>
        r
          .map((c) => {
            const s = String(c == null ? '' : c);
            return /[",\r\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s;
          })
          .join(',')
      )
      .join('\r\n');

  U.clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
  U.round2 = (v) => Math.round(v * 100) / 100;

  root.DGPS = U;
  if (typeof module !== 'undefined' && module.exports) module.exports = U;
})(typeof window !== 'undefined' ? window : globalThis);
