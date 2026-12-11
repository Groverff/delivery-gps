/* مجموعة أيقونات مخصّصة — شبكة 24، سماكة 1.75، أطراف دائرية */
const P = {
  map: '<path d="M9 4 3 6.5v13.5l6-2.5 6 2.5 6-2.5V4l-6 2.5z"/><path d="M9 4v13.5M15 6.5V20"/>',
  live: '<circle cx="12" cy="12" r="3"/><circle cx="12" cy="12" r="8"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>',
  zones: '<path d="m12 3 7.5 4.3v8.6L12 20.2l-7.5-4.3V7.3z"/><path d="M12 3v8.5M4.5 7.3 12 11.5l7.5-4.2"/>',
  users: '<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.4-3 2.7-4.8 5.5-4.8s5.1 1.8 5.5 4.8"/><circle cx="17" cy="9" r="2.4"/><path d="M16.5 14.3c2.3.1 3.8 1.5 4.3 3.7"/>',
  userplus: '<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.4-3 2.7-4.8 5.5-4.8s5.1 1.8 5.5 4.8M18 8v6M15 11h6"/>',
  receipt: '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6M9 16h3"/>',
  box: '<path d="M12 3 3.5 7.5v9L12 21l8.5-4.5v-9z"/><path d="M3.5 7.5 12 12l8.5-4.5M12 12v9"/>',
  route: '<circle cx="6" cy="18" r="2.2"/><circle cx="18" cy="6" r="2.2"/><path d="M8.2 18H15a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h6.8"/>',
  chart: '<path d="M5 20v-7M12 20V5M19 20V10M3 20h18"/>',
  tag: '<path d="M3 12V4h8l10 10-8 8z"/><circle cx="7.5" cy="8.5" r="1.2"/>',
  tasks: '<path d="M8 3h8v3H8z"/><path d="M6 5H5v16h14V5h-1M9 12l2 2 4-4M9 17h6"/>',
  store: '<path d="m4 9 1.5-5h13L20 9"/><path d="M4 9a2.7 2.7 0 0 0 5.3 0 2.7 2.7 0 0 0 5.4 0A2.7 2.7 0 0 0 20 9"/><path d="M5 12v8h14v-8M10 20v-4h4v4"/>',
  wallet: '<path d="M4 7a2 2 0 0 1 2-2h12v3"/><path d="M4 7v11a2 2 0 0 0 2 2h14V8H6a2 2 0 0 1-2-1M16 14h2"/>',
  shield: '<path d="M12 3 4.5 6v5.5c0 4.5 3 8 7.5 9.5 4.5-1.5 7.5-5 7.5-9.5V6z"/><path d="m9 12 2.2 2.2L15.5 10"/>',
  sliders: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  bell: '<path d="M6 16v-5a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>',
  search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>',
  layers: '<path d="m12 3-9 5 9 5 9-5z"/><path d="m3 12.5 9 5 9-5M3 16.5l9 5 9-5"/>',
  refresh: '<path d="M20 11a8 8 0 0 0-14.5-3.5M4 4v4h4M4 13a8 8 0 0 0 14.5 3.5M20 20v-4h-4"/>',
  truck: '<path d="M2.5 6.5h11v10h-11zM13.5 10h4l3 3v3.5h-7"/><circle cx="7" cy="17.5" r="1.8"/><circle cx="17" cy="17.5" r="1.8"/>',
  phone: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a1 1 0 0 1-1 1A15 15 0 0 1 4 5a1 1 0 0 1 1-1z"/>',
  menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
  grid: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.6"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  minus: '<path d="M5 12h14"/>',
  left: '<path d="m14.5 6-6 6 6 6"/>',
  right: '<path d="m9.5 6 6 6-6 6"/>',
  down: '<path d="m6 9.5 6 6 6-6"/>',
  up: '<path d="m6 14.5 6-6 6 6"/>',
  back: '<path d="M19 12H5M11 6l-6 6 6 6"/>',
  check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>',
  edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="m13.5 6.5 4 4"/>',
  trash: '<path d="M5 7h14M9 7V4h6v3M7 7l1 13h8l1-13M10 11v6M14 11v6"/>',
  play: '<path d="M7.5 4.5v15l12-7.5z"/>',
  pause: '<path d="M8 5v14M16 5v14"/>',
  nav: '<path d="m12 3 7 17-7-4-7 4z"/>',
  speed: '<path d="M4 17a8 8 0 1 1 16 0"/><path d="m12 17 4-5"/>',
  compass: '<circle cx="12" cy="12" r="8.5"/><path d="m15.5 8.5-2 5-5 2 2-5z"/>',
  download: '<path d="M12 4v11M7.5 11 12 15.5 16.5 11M5 20h14"/>',
  upload: '<path d="M12 16V5M7.5 9 12 4.5 16.5 9M5 20h14"/>',
  calendar: '<path d="M4 6h16v14H4zM4 10h16M8 3v4M16 3v4"/>',
  clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7v5l3 2"/>',
  pin: '<path d="M12 21s-6.5-6-6.5-11a6.5 6.5 0 0 1 13 0c0 5-6.5 11-6.5 11z"/><circle cx="12" cy="10" r="2.3"/>',
  volume: '<path d="M4 10v4h3l5 4V6L7 10z"/><path d="M16 9a4 4 0 0 1 0 6M18.5 6.5a8 8 0 0 1 0 11"/>',
  mute: '<path d="M4 10v4h3l5 4V6L7 10z"/><path d="m16 9 5 6M21 9l-5 6"/>',
  eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>',
  eyeoff: '<path d="M3 3l18 18M10.6 5.7A9 9 0 0 1 12 5.5c6 0 9.5 6.5 9.5 6.5a16 16 0 0 1-3 3.7M6.6 7.1A15 15 0 0 0 2.5 12S6 18.5 12 18.5a9 9 0 0 0 4-.9"/>',
  filter: '<path d="M4 5h16l-6 8v6l-4-2v-4z"/>',
  lock: '<path d="M6 11h12v9H6z"/><path d="M8.5 11V8a3.5 3.5 0 0 1 7 0v3"/>',
  coin: '<circle cx="12" cy="12" r="8.5"/><path d="M14.6 9.6C14.2 8.7 13.3 8.2 12 8.2c-1.5 0-2.5.7-2.5 1.9s1 1.5 2.5 1.9 2.5.7 2.5 1.9-1 2-2.5 2c-1.3 0-2.3-.6-2.7-1.6M12 6.5v1.7M12 16v1.5"/>',
  alert: '<path d="M12 4 21 19H3z"/><path d="M12 10v4M12 16.7v.1"/>',
  cube: '<path d="M12 3 4 7.5v9L12 21l8-4.5v-9z"/><path d="M12 12 4 7.5M12 12l8-4.5M12 12v9"/>',
  share: '<circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="18" cy="18" r="2.5"/><path d="m8.2 10.8 7.6-3.6M8.2 13.2l7.6 3.6"/>',
  locate: '<circle cx="12" cy="12" r="3.5"/><path d="M12 2v4M12 18v4M2 12h4M18 12h4"/>',
  sat: '<circle cx="12" cy="12" r="4"/><path d="m5 5 3 3M16 16l3 3M19 5l-3 3M8 16l-3 3"/>',
  star: '<path d="m12 3.5 2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 16.9l-5.2 2.8 1-5.9-4.3-4.1 5.9-.8z"/>',
  flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
  info: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5M12 8v.1"/>',
  stop: '<rect x="6" y="6" width="12" height="12" rx="2"/>',
  history: '<path d="M4 12a8 8 0 1 0 2.5-5.8M4 4v4h4"/><path d="M12 8v4l3 2"/>',
  cloud: '<path d="M7 18a4 4 0 0 1-.6-7.9A5.5 5.5 0 0 1 17 9.5a4.2 4.2 0 0 1 0 8.5z"/>',
  dot: '<circle cx="12" cy="12" r="3"/>',
  /* أسهم المناورات */
  m_straight: '<path d="M12 20V5M6.5 10.5 12 5l5.5 5.5"/>',
  m_right: '<path d="M7 20v-7a4 4 0 0 1 4-4h7M14 5l4 4-4 4"/>',
  m_left: '<path d="M17 20v-7a4 4 0 0 0-4-4H6M10 5 6 9l4 4"/>',
  m_sright: '<path d="M8 20v-4l7-7M10 9h5v5"/>',
  m_sleft: '<path d="M16 20v-4L9 9M14 9H9v5"/>',
  m_hright: '<path d="M7 5l9 9M16 8v6h-6M7 20V9"/>',
  m_hleft: '<path d="M17 5l-9 9M8 8v6h6M17 20V9"/>',
  m_uturn: '<path d="M8 20V9a4 4 0 0 1 8 0v5M12.5 11.5 16 15l3.5-3.5"/>',
  m_round: '<circle cx="12" cy="11" r="4"/><path d="M12 20v-5M17 6l2-2M19 8V4h-4"/>',
  m_arrive: '<path d="M5 21V4M5 4h12l-2.5 4L17 12H5"/>',
  m_depart: '<path d="m12 3 6 15-6-3.5L6 18z"/>',
};

/** يعيد وسم SVG جاهز */
export const ic = (name, cls = '') =>
  `<svg class="ic ${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${P[name] || P.dot}</svg>`;

export const ICON_NAMES = Object.keys(P);

/** أيقونة المناورة من نوع/اتجاه OSRM */
export function maneuverIcon(type, mod) {
  if (type === 'arrive') return 'm_arrive';
  if (type === 'depart') return 'm_depart';
  if (type === 'roundabout' || type === 'rotary' || type === 'roundabout turn' || type === 'exit roundabout' || type === 'exit rotary') return 'm_round';
  switch (mod) {
    case 'left': return 'm_left';
    case 'right': return 'm_right';
    case 'slight left': return 'm_sleft';
    case 'slight right': return 'm_sright';
    case 'sharp left': return 'm_hleft';
    case 'sharp right': return 'm_hright';
    case 'uturn': return 'm_uturn';
    default: return 'm_straight';
  }
}
