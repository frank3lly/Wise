/* Wise client prototype
   Vanilla JS, no build step. All data is local and illustrative. */

const ICONS = {
  'alert': '<path d="M12 3.5L21.5 20.5H2.5Z"/><path d="M12 9V14.5M12 16.8V17.6"/>',
  'all': '<path d="M4 4H10V10H4Z M14 4H20V10H14Z M4 14H10V20H4Z M14 14H20V20H14Z"/>',
  'archive': '<path d="M4 4.5H20V8.5H4Z"/><path d="M5.5 8.5V19.5H18.5V8.5"/><path d="M10 12.5H14"/>',
  'arrow-left': '<path d="M20.5 16L8.5 9.3"/><path d="M8.5 9.3l1.1 3.85M8.5 9.3l3.9-1"/>',
  'arrow-right': '<path d="M3.5 16L15.5 9.3"/><path d="M15.5 9.3l-1.1 3.85M15.5 9.3l-3.9-1"/>',
  'book': '<path d="M2.5 21L21.5 10.3"/><circle /><circle /><path d="M8.8 13.4L7.4 16.8"/><path d="M7.4 16.8L5.8 19.1"/><path d="M8.8 13.4L10.4 12.8"/>',
  'bookmark': '<path d="M6.5 3H17.5V15L6.5 8.8Z"/>',
  'bookmark-add': '<path d="M4.5 3H15.5V15L4.5 8.8Z"/><path d="M18.5 5V11M15.5 8H21.5"/>',
  'capture': '<path d="M3.5 7.5H7.4L9 5H15L16.6 7.5H20.5V18.5H3.5Z"/><circle />',
  'chart': '<path d="M3 20.5H21"/><path d="M6.5 20.5V14.7M11 20.5V12.2M15.5 20.5V9.7"/><path d="M4.5 15.8L20.5 6.8"/><circle />',
  'check': '<path d="M4 12.6L8.6 17.5L20 11.1"/>',
  'check-circle': '<circle /><path d="M8 12.4L10.8 15.2L16.4 12.1"/>',
  'chevron': '<path d="M9 8.4L15.5 12L9 15.6"/>',
  'chevron-down': '<path d="M8.4 9L12 15.5L15.6 9"/>',
  'chevron-left': '<path d="M15 8.4L8.5 12L15 15.6"/>',
  'clock': '<circle /><path d="M12 12L16.5 9.5"/><path d="M12 12L9.2 13.6"/>',
  'close': '<path d="M5.5 4L18.5 20"/><path d="M18.5 6.5L5.5 13.8"/>',
  'contents': '<path d="M8 5.5H20M8 12H16.5M8 18.5H13"/><path d="M4 4.5V6.5M4 11V13M4 17.5V19.5"/>',
  'copy': '<path d="M8.5 8.5H19.5V19.5H8.5Z"/><path d="M15.5 4.5H4.5V15.5"/>',
  'device': '<path d="M4.5 3H19.5V21H4.5Z"/><circle /><path d="M7.5 17L16.5 11.9"/>',
  'edit': '<path d="M17.8 4L14.2 10"/><path d="M5 19.5L15.5 13.6"/>',
  'highlight': '<path d="M4 16.5L17 9.2M4 20.5L17 13.2"/><path d="M19 3.5L15.3 9.9"/>',
  'library': '<path d="M2.5 19.5L21.5 8.8"/><path d="M6 17.5V7.5H8.5V16.1"/><path d="M10.9 14.8V4H13.4V13.4"/><path d="M15.8 12V5H18.3V10.6"/>',
  'list': '<path d="M8 5.5H20M8 12H16.5M8 18.5H13"/><path d="M4 4.5V6.5M4 11V13M4 17.5V19.5"/>',
  'locate': '<circle /><path d="M12 2.5V6M12 18V21.5M2.5 12H6M18 12H21.5"/>',
  'minus': '<path d="M5 12H19"/>',
  'note': '<path d="M6 3H15L18 4.7V21H6Z"/><path d="M15 3V4.7H18"/><path d="M9.5 7V18"/><path d="M12 16.8L17 14"/>',
  'offline': '<circle /><path d="M5 5L19 19"/>',
  'page-next': '<path d="M5 19.5L21 10.5"/><circle /><path d="M21 10.5l-1 3.7M21 10.5l-3.7-1.1"/>',
  'page-prev': '<path d="M5 19.5L21 10.5"/><circle /><path d="M5 19.5l3.7-1M5 19.5l.9 3.1"/>',
  'pause': '<circle /><path d="M9.5 8.5V15.5M14.5 8.5V15.5"/>',
  'plus': '<path d="M12 4.5V19.5"/><path d="M5 14.4L19 6.6"/>',
  'reading': '<path d="M2.5 21L21.5 10.3"/><circle /><circle /><path d="M8.8 13.4L7.4 16.8"/><path d="M7.4 16.8L5.8 19.1"/><path d="M8.8 13.4L10.4 12.8"/>',
  'search': '<circle /><path d="M16.2 13.7L21 16.4"/>',
  'settings': '<path d="M3 12.5L21 2.4"/><path d="M3 21.5L21 11.4"/><circle /><circle />',
  'sort': '<path d="M4 7H20M4 12H15M4 17H10"/>',
  'star': '<path d="M12 3.2L14.9 9.3L21.6 10.2L16.8 14.9L17.9 21.5L12 18.4L6.1 21.5L7.2 14.9L2.4 10.2L9.1 9.3Z"/>',
  'star-filled': '<path d="M12 3.2L14.9 9.3L21.6 10.2L16.8 14.9L17.9 21.5L12 18.4L6.1 21.5L7.2 14.9L2.4 10.2L9.1 9.3Z" fill="currentColor"/>',
  'stats': '<path d="M3 20.5H21"/><path d="M6.5 20.5V14.7M11 20.5V12.2M15.5 20.5V9.7"/><path d="M4.5 15.8L20.5 6.8"/><circle />',
  'storage': '<path d="M6 3.5H19V20.5H6Z"/><path d="M9.5 3.5V20.5"/><circle fill="currentColor" stroke="none"/><path d="M12 14.5H16.5M12 17.5H16.5"/>',
  'sync': '<path d="M12 5A7 7 0 0 1 19 12"/><path d="M12 19A7 7 0 0 1 5 12"/><path d="M19 12l-2.6-1.4M19 12l1.4-2.6"/><path d="M5 12l2.6 1.4M5 12l-1.4 2.6"/><circle fill="currentColor" stroke="none"/>',
  'translate': '<path d="M3.5 18L8.5 6L13.5 18"/><path d="M5.4 14L10.8 11"/><path d="M15.5 6H21.5M18.5 6V18M15.5 18H21.5"/>',
  'trash': '<path d="M4 10.5L20 1.5"/><path d="M10.5 4.9L14.5 2.65"/><path d="M5 14L19 6.1L17.4 21H6.6Z"/>',
  'type': '<path d="M5 19L12 5L19 19"/><path d="M7.5 14L14.5 10"/>',
  'upload': '<path d="M4 15V20H20V15"/><path d="M7 16L17 10.4"/><path d="M17 10.4l-.9 3.2M17 10.4l-3.3-.9"/>',
  'zen': '<circle /><path d="M3.5 20L20.5 10.5"/>',
};

function icon(name) {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="square" stroke-linejoin="miter" aria-hidden="true">${ICONS[name] || ''}</svg>`;
}

function hydrateIcons(root = document) {
  root.querySelectorAll('[data-icon]:not([data-icon-done])').forEach((el) => {
    el.innerHTML = icon(el.dataset.icon);
    el.dataset.iconDone = 'true';
  });
}

/* ---------- data ---------- */

const BOOKS = [
  {
    id: 'meditations',
    title: 'Meditations',
    author: 'Marcus Aurelius',
    status: 'reading',
    progress: 34,
    page: 74,
    total: 254,
    format: 'EPUB',
    size: '1.2 MB',
    year: 'c. 180',
    cover: 'moon',
    lastRead: 0,
    lastLabel: '2h ago',
    blurb:
      'Notes to himself, written on campaign. Not a theory of the good life, but a practice of returning to it — one sentence, one morning, one page at a time.',
    reader: {
      chapter: 'Book II / On the disposition of the mind',
      heading: 'II',
      paras: [
        'Begin the morning by saying to thyself, I shall meet with the busy-body, the ungrateful, arrogant, deceitful, envious, unsocial. All these things happen to them by reason of their ignorance of what is good and evil.',
        'But I who have seen the nature of the good that it is beautiful, and of the bad that it is ugly, and the nature of him who does wrong, that it is akin to me, not only of the same blood or seed, but that it participates in the same intelligence and the same portion of the divinity, I can neither be injured by any of them, for no one can fix on me what is ugly, nor can I be angry with my kinsman, nor hate him.',
        'For <mark>we are made for co-operation, like feet, like hands, like eyelids, like the rows of the upper and lower teeth</mark><button class="reader-note-pin" type="button" data-reader-panel="notes" aria-label="Open note">1</button>. To act against one another then is contrary to nature; and it is acting against one another to be vexed and to turn away.',
        'This thou must always bear in mind, what is the nature of the whole, and what is my nature, and how this is related to that, and what kind of a part it is of what kind of a whole; and that there is no one who hinders thee from always doing and saying the things which are according to the nature of which thou art a part.',
        'Of human life the time is a point, and the substance is a flux, and the perception dull, and the composition of the whole body subject to putrefaction, and the soul a whirl, and fortune hard to divine, and fame a thing devoid of judgement. In short, everything which is of the body is a river; everything which is of the soul is a dream and vapour; life is a warfare and a stranger\u2019s sojourn, and after-fame is oblivion.',
        'What then is that which is able to conduct a man? One thing, and only one: philosophy. But this consists in keeping the guardian spirit within a man free from violence and unharmed, superior to pain and pleasure, doing nothing without a purpose, nor yet falsely and with hypocrisy.',
      ],
      note: {
        label: 'Margin note / page 74',
        text: 'The repeated return is the point. Not the summit — the return.',
      },
    },
    notes: [
      {
        quote: 'we are made for co-operation, like feet, like hands, like eyelids',
        note: 'The repeated return is the point. Not the summit — the return.',
        page: 74,
        color: 'yellow',
      },
      {
        quote: 'The time is at hand when thou shalt have forgotten all things',
        note: 'Memento mori, but gentler. A reason to begin again, not to give up.',
        page: 82,
        color: 'blue',
      },
      {
        quote: 'life is a warfare and a stranger\u2019s sojourn',
        note: 'The image is harsh; the instruction underneath it is calm.',
        page: 91,
        color: 'green',
      },
    ],
  },
  {
    id: 'sisyphus',
    title: 'The Myth of Sisyphus',
    author: 'Albert Camus',
    status: 'reading',
    progress: 68,
    page: 122,
    total: 180,
    format: 'EPUB',
    size: '1.4 MB',
    year: '1942',
    cover: 'stamp',
    lastRead: 1,
    lastLabel: 'yesterday',
    blurb:
      'The absurd, the everyday, and the refusal to look away. Read alongside the image that started this whole system: the stone, the slope, the return.',
    reader: {
      chapter: 'The absurd / An editorial note',
      heading: 'S',
      paras: [
        'The gods had condemned Sisyphus to ceaselessly rolling a boulder to the top of a mountain. Each time the stone reached the summit, it rolled back down. The punishment was not the effort. It was the return.',
        'This design reference uses an original editorial passage in place of the published text. The reader is the same: a page, a position, a margin for a thought, and a reason to come back tomorrow.',
        'The stone is not the obstacle to the work. The stone is the work. The slope is not what stands between you and the page. The slope is the page.',
      ],
      note: {
        label: 'Prototype excerpt / not the published text',
        text: 'This passage is written for the design reference. The final app opens the imported EPUB file.',
      },
    },
    notes: [],
  },
  {
    id: 'walden',
    title: 'Walden',
    author: 'Henry David Thoreau',
    status: 'unread',
    progress: 0,
    page: 0,
    total: 352,
    format: 'EPUB',
    size: '2.1 MB',
    year: '1854',
    cover: 'lines',
    lastRead: 4,
    lastLabel: 'unread',
    blurb:
      'A deliberate life, measured in seasons. The original quiet book: one pond, two years, and an argument for paying attention on purpose.',
    reader: {
      chapter: 'Economy / Where I lived, and what I lived for',
      heading: 'I',
      paras: [
        'When I wrote the following pages, or rather the bulk of them, I lived alone, in the woods, a mile from any neighbor, in a house which I had built myself, on the shore of Walden Pond, in Concord, Massachusetts, and earned my living by the labor of my hands only.',
        'I lived there two years and two months. At present I am a sojourner in civilized life again.',
        'The mass of men lead lives of quiet desperation. What is called resignation is confirmed desperation. But it is a characteristic of wisdom not to do desperate things.',
      ],
    },
    notes: [],
  },
  {
    id: 'letters',
    title: 'Letters from a Stoic',
    author: 'Seneca',
    status: 'finished',
    progress: 100,
    page: 480,
    total: 480,
    format: 'PDF',
    size: '3.4 MB',
    year: 'c. 65',
    cover: 'index',
    lastRead: 3,
    lastLabel: '3 days ago',
    blurb:
      'Letters to a friend, written as if time were the only real inheritance. Finished on 2 December. One to return to at the start of a year.',
    reader: {
      chapter: 'Letter I / On saving time',
      heading: 'I',
      paras: [
        'Continue to act thus, my dear Lucilius — set yourself free for your own sake; gather and save your time, which till lately has been forced from you, or filched away, or has merely slipped from your hands.',
        'Make yourself believe the truth of my words — that certain moments are torn from us, that some are gently removed, and that others glide beyond our reach. The most disgraceful kind of loss, however, is that which takes place through negligence.',
        'Hold every hour in your grasp. Lay hold of today\u2019s task, and you will not need to depend so much upon tomorrow\u2019s. While we are postponing, life speeds by.',
      ],
    },
    notes: [
      {
        quote: 'Hold every hour in your grasp.',
        note: 'The first page I highlighted in the new app. Fitting.',
        page: 12,
        color: 'pink',
      },
    ],
  },
  {
    id: 'disquiet',
    title: 'The Book of Disquiet',
    author: 'Fernando Pessoa',
    status: 'reading',
    progress: 12,
    page: 48,
    total: 400,
    format: 'EPUB',
    size: '1.7 MB',
    year: '1982',
    cover: 'grid',
    lastRead: 2,
    lastLabel: 'yesterday',
    blurb:
      'A ledger of small, unfinished days. The reading is less a story than a weather system: fragments, weather, a window, a street, a self at a desk.',
    reader: {
      chapter: 'Fragment 48 / A note on the text',
      heading: '48',
      paras: [
        'This design reference uses an original editorial passage in place of the published text. It keeps the shape of the book: a fragment, a desk, a window, and the quiet arithmetic of a day that has not yet decided what it is.',
        'I have done nothing today, and the nothing has taken all day. There is a kind of work in that, though it leaves no page to show for it.',
        'The window is the same window. The street is the same street. The difference is only in the sentence I bring to them.',
      ],
      note: {
        label: 'Prototype excerpt / not the published text',
        text: 'This passage is written for the design reference. The final app opens the imported EPUB file.',
      },
    },
    notes: [],
  },
  {
    id: 'zarathustra',
    title: 'Thus Spoke Zarathustra',
    author: 'Friedrich Nietzsche',
    status: 'unread',
    progress: 0,
    page: 0,
    total: 336,
    format: 'EPUB',
    size: '1.9 MB',
    year: '1883',
    cover: 'rings',
    lastRead: 6,
    lastLabel: 'unread',
    blurb:
      'A prophet comes down from the mountain and finds the market indifferent. A strange, bright, difficult book about making a self worth returning to.',
    reader: {
      chapter: 'Zarathustra\u2019s prologue',
      heading: 'I',
      paras: [
        'When Zarathustra was thirty years old, he left his home and the lake of his home, and went into the mountains. Here he had the enjoyment of his spirit and his solitude and he did not weary of it for ten years.',
        'But at last his heart turned — and one morning he rose with the dawn, stepped before the sun, and spoke to it thus: “Great star! What would your happiness be, if you had not those for whom you shine?”',
        '“I must descend into the depths: as thou doest in the evening, when thou goest behind the sea and givest light also to the nether-world, thou exuberant star!”',
      ],
    },
    notes: [],
  },
  {
    id: 'republic',
    title: 'The Republic',
    author: 'Plato',
    status: 'finished',
    progress: 100,
    page: 416,
    total: 416,
    format: 'PDF',
    size: '4.2 MB',
    year: 'c. 375 BC',
    cover: 'type',
    lastRead: 5,
    lastLabel: 'last week',
    blurb:
      'A conversation that begins at a festival and ends by asking what justice is. Finished on 18 November. The margins are full.',
    reader: {
      chapter: 'Book I / The argument begins',
      heading: 'I',
      paras: [
        'I went down yesterday to the Piraeus with Glaucon the son of Ariston, that I might offer up my prayers to the goddess; and also because I wanted to see in what manner they would celebrate the festival, which was a new thing.',
        'I was delighted with the procession of the inhabitants; but that of the Thracians was equally, if not more, beautiful.',
        'When we had finished our prayers and viewed the spectacle, we turned in the direction of the city; and at that instant Polemarchus the son of Cephalus chanced to catch sight of us from a distance as we were starting on our way home, and told his servant to run and bid us wait for him.',
      ],
    },
    notes: [],
  },
  {
    id: 'artofwar',
    title: 'The Art of War',
    author: 'Sun Tzu',
    status: 'unread',
    progress: 0,
    page: 0,
    total: 144,
    format: 'EPUB',
    size: '0.6 MB',
    year: '5th c. BC',
    cover: 'slope',
    lastRead: 7,
    lastLabel: 'unread',
    blurb:
      'Thirteen short chapters on conflict, deception, terrain and restraint. Less a manual for war than a manual for not spending yourself in the wrong fight.',
    reader: {
      chapter: 'I / Laying plans',
      heading: 'I',
      paras: [
        'Sun Tzu said: The art of war is of vital importance to the State. It is a matter of life and death, a road either to safety or to ruin. Hence it is a subject of inquiry which can on no account be neglected.',
        'The art of war is governed by five constant factors, all of which need to be taken into account. These are: the Moral Law; Heaven; Earth; the Commander; Method and discipline.',
        'All warfare is based on deception. Hence, when able to attack, we must seem unable; when using our forces, we must seem inactive; when we are near, we must make the enemy believe we are far away; when far away, we must make him believe we are near.',
      ],
    },
    notes: [],
  },
];

const DAILY_30 = [
  34, 28, 0, 22, 41, 18, 0, 39, 46, 26, 0, 20, 39, 32, 0, 48, 36, 24, 0, 42,
  30, 18, 42, 0, 45, 37, 22, 46, 31, 0,
];

const PER_BOOK = [
  { title: 'Meditations', minutes: 252 },
  { title: 'The Myth of Sisyphus', minutes: 218 },
  { title: 'Letters from a Stoic', minutes: 130 },
  { title: 'Walden', minutes: 106 },
  { title: 'The Book of Disquiet', minutes: 60 },
];

const SESSIONS = [
  { date: '04 Dec', book: 'Meditations', minutes: 42, pages: 18 },
  { date: '03 Dec', book: 'The Myth of Sisyphus', minutes: 26, pages: 12 },
  { date: '02 Dec', book: 'Letters from a Stoic', minutes: 18, pages: 8 },
  { date: '01 Dec', book: 'Meditations', minutes: 35, pages: 14 },
  { date: '30 Nov', book: 'Walden', minutes: 22, pages: 10 },
];

const TIME_OF_DAY = [
  { label: 'Morning', range: '06–12', percent: 14 },
  { label: 'Afternoon', range: '12–18', percent: 27 },
  { label: 'Evening', range: '18–23', percent: 38 },
  { label: 'Night', range: '23–06', percent: 21 },
];

const TOC = [
  ['Book I', 'On the duties of a rational being', 12],
  ['Book II', 'On the disposition of the mind', 68],
  ['Book III', 'On the nature of the whole', 104],
  ['Book IV', 'On the retreat within', 138],
  ['Book V', 'On the art of living', 172],
  ['Book VI', 'On the present moment', 204],
  ['Book VII', 'On the discipline of assent', 236],
  ['Book VIII', 'On the discipline of desire', 268],
  ['Book IX', 'On the discipline of action', 300],
  ['Book X', 'On the common good', 332],
  ['Book XI', 'On the shortness of life', 364],
  ['Book XII', 'On the return', 396],
];

const state = {
  screen: 'library',
  filter: 'all',
  query: '',
  sort: 'recent',
  readerBookId: 'meditations',
  readerTheme: 'dark',
  readerFontSize: 19,
  readerLineHeight: 1.85,
  readerPanel: null,
  zen: false,
  syncing: false,
  chartRange: 30,
  pendingFile: null,
  imported: [],
};

const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));

const app = $('#app');
const reader = $('#reader');
const bookGrid = $('#bookGrid');
const libraryEmpty = $('#libraryEmpty');
const shelfCount = $('#shelfCount');
const toastEl = $('#toast');
let toastTimer = null;

/* ---------- helpers ---------- */

function esc(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function pad(value) {
  return String(value).padStart(2, '0');
}

function minutesLabel(total) {
  const h = Math.floor(total / 60);
  const m = total % 60;
  return h ? `${h}h ${m}m` : `${m}m`;
}

function toast(message) {
  toastEl.textContent = message;
  toastEl.classList.add('is-visible');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toastEl.classList.remove('is-visible'), 2600);
}

function coverMarkup(book, extra = '') {
  return `<div class="cover cover--${book.cover} ${extra}" role="img" aria-label="Cover of ${esc(book.title)}">
    <div class="cover__top"><span>W / ${pad(book.lastRead + 1)}</span><span>${book.format}</span></div>
    <div class="cover__art"></div>
    <div class="cover__title">${esc(book.title)}</div>
    <div class="cover__author">${esc(book.author)}</div>
    <div class="cover__action">Open volume</div>
  </div>`;
}

function getBook(id) {
  return BOOKS.find((b) => b.id === id);
}

function statusLabel(status) {
  return status === 'reading' ? 'Reading' : status === 'finished' ? 'Finished' : 'Unread';
}

/* ---------- library ---------- */

function visibleBooks() {
  let books = BOOKS.slice();
  if (state.filter !== 'all') {
    books = books.filter((b) => b.status === state.filter);
  }
  const query = state.query.trim().toLowerCase();
  if (query) {
    books = books.filter(
      (b) =>
        b.title.toLowerCase().includes(query) ||
        b.author.toLowerCase().includes(query) ||
        b.year.toLowerCase().includes(query),
    );
  }
  if (state.sort === 'title') books.sort((a, b) => a.title.localeCompare(b.title));
  else if (state.sort === 'author') books.sort((a, b) => a.author.localeCompare(b.author));
  else if (state.sort === 'progress') books.sort((a, b) => b.progress - a.progress);
  else books.sort((a, b) => a.lastRead - b.lastRead);
  return books;
}

function bookCard(book) {
  return `<article class="book-card" data-book-card="${book.id}">
    <a class="book-card__open" href="#" data-open-book="${book.id}" aria-label="Open details for ${esc(book.title)}">
      ${coverMarkup(book)}
      <div class="book-card__meta">
        <h3 class="book-card__title">${esc(book.title)}</h3>
        <p class="book-card__author">${esc(book.author)}</p>
        <div class="book-card__status"><span>${statusLabel(book.status)}</span><em>${book.progress}%</em></div>
        <div class="book-card__progress"><span style="width:${book.progress}%"></span></div>
      </div>
    </a>
  </article>`;
}

function renderLibrary() {
  const books = visibleBooks();
  bookGrid.innerHTML = books.map(bookCard).join('');
  libraryEmpty.classList.toggle('is-visible', books.length === 0);
  const reading = BOOKS.filter((b) => b.status === 'reading').length;
  const finished = BOOKS.filter((b) => b.status === 'finished').length;
  const unread = BOOKS.filter((b) => b.status === 'unread').length;
  const total = BOOKS.length;
  shelfCount.textContent = `${pad(total)} books / ${pad(reading)} in progress`;
  const labels = { all: total, reading, finished, unread };
  $$('.chip').forEach((chip) => {
    const key = chip.dataset.filter;
    chip.textContent = `${key[0].toUpperCase()}${key.slice(1)} ${pad(labels[key])}`;
  });
  const h1 = $('.screen--library h1');
  if (h1) h1.innerHTML = `Library<sup>${pad(total)}</sup>`;
  const libraryCount = $('.nav__item[data-go="library"] .nav__count');
  if (libraryCount) libraryCount.textContent = pad(total);
  renderContinue();
  $('#emptyTitle').textContent = state.query ? 'No matching volumes' : 'Nothing on this shelf';
  $('#emptyText').textContent = state.query
    ? `Nothing in the library matches “${state.query}”. Try another word or clear the search.`
    : 'This filter is empty. Try another shelf, or import something new.';
  hydrateIcons(bookGrid);
}

function renderContinue() {
  const med = getBook('meditations');
  if (!med) return;
  if ($('#continueCover').childElementCount === 0) $('#continueCover').innerHTML = coverMarkup(med);
  $('#continueKicker').textContent = `Continue reading / ${med.progress}%`;
  $('#continueTitle').textContent = med.title;
  $('#continueAuthor').textContent = `${med.author} · Book II`;
  $('#continueProgressBar').style.width = `${med.progress}%`;
  $('#continuePage').textContent = `Page ${med.page} / ${med.total}`;
  $('#continueTime').textContent = `${minutesLabel(Math.max(1, Math.round((med.total - med.page) * 1.4)))} left`;
}

function setFilter(filter) {
  state.filter = filter;
  $$('.chip').forEach((chip) => chip.setAttribute('aria-pressed', String(chip.dataset.filter === filter)));
  renderLibrary();
}

/* ---------- navigation ---------- */

function go(screen) {
  state.screen = screen;
  app.dataset.screen = screen;
  $$('[data-screen-panel]').forEach((panel) => {
    panel.classList.toggle('is-active', panel.dataset.screenPanel === screen);
  });
  $$('[data-go]').forEach((item) => {
    if (item.closest('.bottomnav') || item.closest('.rail')) {
      if (item.dataset.go === screen) item.setAttribute('aria-current', 'page');
      else item.removeAttribute('aria-current');
    }
  });
  if (screen === 'library') renderLibrary();
  if (screen === 'stats') renderStats();
  if (screen === 'reader') {
    closeReaderPanel();
    renderReader(state.readerBookId);
  }
  window.scrollTo({ top: 0, behavior: 'instant' });
  $('#viewport').scrollTop = 0;
}

function closeOverlays() {
  $('#scrim').classList.remove('is-open');
  $('#detailDrawer').classList.remove('is-open');
  $('#importModal').classList.remove('is-open');
  document.body.classList.remove('has-overlay');
}

function openDetail(id) {
  const book = getBook(id);
  if (!book) return;
  $('#mobileSearch').classList.remove('is-open');
  const notes = book.notes || [];
  const noteMarkup = notes.length
    ? `<ul class="detail__annotations">${notes
        .map(
          (n) => `<li>
            <blockquote>${esc(n.quote)}</blockquote>
            <p>${esc(n.note)}</p>
            <span>Page ${n.page} · ${n.color} highlight</span>
          </li>`,
        )
        .join('')}</ul>`
    : `<p class="mono-label muted" style="padding: 16px 0; border-bottom: 1px solid var(--line)">No notes yet in this volume.</p>`;
  const action =
    book.status === 'finished' ? 'Read again' : book.status === 'unread' ? 'Start reading' : 'Continue reading';
  $('#detailBody').innerHTML = `
    <div class="detail__top">
      <div class="detail__cover">${coverMarkup(book)}</div>
      <div>
        <div class="detail__kicker">${book.format} / ${book.year} / ${statusLabel(book.status)}</div>
        <h2 class="detail__title">${esc(book.title)}</h2>
        <div class="detail__author">${esc(book.author)}</div>
        <div class="detail__meta">
          <span class="tag">${book.format}</span>
          <span class="tag">${book.size}</span>
          <span class="tag">${book.total} pp</span>
          <span class="tag tag--solid">${book.progress}%</span>
        </div>
      </div>
    </div>
    <div class="detail__progress">
      <div class="detail__progress-meta"><span>Page ${book.page} of ${book.total}</span><span>${book.lastLabel}</span></div>
      <div class="detail__progress-line"><span style="width:${book.progress}%"></span></div>
    </div>
    <div class="detail__actions">
      <button class="btn" type="button" data-open-reader="${book.id}">${action}<span data-icon="arrow-right"></span></button>
      <button class="btn btn--outline" type="button" data-detail-bookmark="${book.id}" aria-label="Bookmark this volume"><span data-icon="bookmark"></span></button>
    </div>
    <p class="detail__desc">${esc(book.blurb)}</p>
    <div class="detail__subhead"><span>Notes &amp; highlights</span><span>${pad(notes.length)}</span></div>
    ${noteMarkup}
  `;
  hydrateIcons($('#detailBody'));
  $('#scrim').classList.add('is-open');
  $('#detailDrawer').classList.add('is-open');
  document.body.classList.add('has-overlay');
  requestAnimationFrame(() => $('#detailDrawer .drawer__close').focus({ preventScroll: true }));
}

/* ---------- reader ---------- */

const NOTE_EMPTY = `<p class="mono-label muted" style="padding: 16px 0">No notes yet in this volume.</p>`;
const THEMES = [
  ['dark', 'Night', 'theme-card__swatch--dark'],
  ['light', 'Light', 'theme-card__swatch--light'],
  ['sepia', 'Sepia', 'theme-card__swatch--sepia'],
];

function renderReader(id) {
  const book = getBook(id) || BOOKS[0];
  state.readerBookId = book.id;
  $('#readerBookTitle').textContent = book.title;
  $('#readerBookChapter').textContent = book.reader.chapter.split('/')[0].trim();
  $('#readerPage').innerHTML = `
    <div class="reader-chapter">
      <span>${esc(book.reader.chapter)}</span>
      <span>${esc(book.author)}</span>
    </div>
    <h1 class="reader-heading">${esc(book.reader.heading)}</h1>
    ${book.reader.paras
      .map((p, i) => `<p class="${i === 0 ? 'reader-lede' : ''}">${p}</p>`)
      .join('')}
    ${
      book.reader.note
        ? `<div class="reader-note"><strong>${esc(book.reader.note.label)}</strong>${esc(book.reader.note.text)}</div>`
        : ''
    }
    <div class="reader-page__foot">
      <span>Wise / ${book.format}</span>
      <span>${book.page} / ${book.total}</span>
    </div>
  `;
  const progress = Math.max(0, Math.min(100, book.progress));
  $('#readerProgress').value = progress;
  $('#readerProgressFill').style.width = `${progress}%`;
  $('#readerProgressLabel').textContent = `${Math.round(progress)}%`;
  $('#readerPageLabel').textContent = `Page ${book.page} / ${book.total}`;
  $('#readerTimeLabel').textContent = `${minutesLabel(Math.max(1, Math.round((book.total - book.page) * 1.4)))} left`;
  $('#readerMain').scrollTop = 0;
  applyReaderSettings();
  closeReaderPanel();
}

function applyReaderSettings() {
  reader.dataset.theme = state.readerTheme;
  reader.style.setProperty('--reader-font-size', `${state.readerFontSize}px`);
  reader.style.setProperty('--reader-line-height', String(state.readerLineHeight));
  $$('[data-theme-choice]').forEach((button) => {
    button.setAttribute('aria-pressed', String(button.dataset.themeChoice === state.readerTheme));
  });
  $$('[data-font-size]').forEach((button) => {
    button.setAttribute('aria-pressed', String(Number(button.dataset.fontSize) === state.readerFontSize));
  });
}

function renderReaderPanel() {
  const mode = state.readerPanel;
  const panel = $('#readerPanel');
  const title = $('#readerPanelTitle');
  const body = $('#readerPanelBody');
  if (!mode) {
    panel.classList.remove('is-open');
    $$('[data-reader-panel]').forEach((button) => button.setAttribute('aria-pressed', 'false'));
    return;
  }
  panel.classList.add('is-open');
  $$('[data-reader-panel]').forEach((button) => {
    if (button.classList.contains('reader-note-pin')) return;
    button.setAttribute('aria-pressed', String(button.dataset.readerPanel === mode));
  });
  const book = getBook(state.readerBookId) || BOOKS[0];
  if (mode === 'toc') {
    title.textContent = 'Contents';
    body.innerHTML = `
      <div class="reader-panel__section">
        <div class="panel-label">${esc(book.title)} / ${book.total} pages</div>
        <ul class="toc-list">
          ${TOC.map(
            ([label, heading, page]) => `<li><button type="button" data-toc-page="${page}" ${
              label === book.reader.heading || label === 'Book II' ? 'aria-current="true"' : ''
            }><span>${label} — ${heading}</span><span>${page}</span></button></li>`,
          ).join('')}
        </ul>
      </div>
    `;
  } else if (mode === 'notes') {
    title.textContent = 'Notes';
    const notes = book.notes || [];
    body.innerHTML = `
      <div class="reader-panel__section">
        <div class="panel-label">${notes.length} annotations in this volume</div>
        <ul class="note-list">
          ${
            notes.length
              ? notes
                  .map(
                    (n) => `<li>
                      <p class="note-list__quote">“${esc(n.quote)}”</p>
                      <p class="note-list__note">${esc(n.note)}</p>
                      <div class="note-list__meta"><span>${n.color} / page ${n.page}</span><span>${book.title}</span></div>
                    </li>`,
                  )
                  .join('')
              : NOTE_EMPTY
          }
        </ul>
      </div>
      <div class="reader-panel__section">
        <div class="panel-label">Append a note</div>
        <p style="font-size: 10px; color: var(--read-muted); margin: 8px 0 0; line-height: 1.6">Select a passage, then choose a colour. Notes are stored locally first and synced later.</p>
      </div>
    `;
  } else {
    title.textContent = 'Style';
    body.innerHTML = `
      <div class="reader-panel__section">
        <div class="panel-label">Surface</div>
        <div class="theme-grid">
          ${THEMES.map(
            ([key, label, swatch]) => `<button class="theme-card" type="button" data-theme-choice="${key}" aria-pressed="${key === state.readerTheme}">
              <span class="theme-card__swatch ${swatch}"></span>${label}
            </button>`,
          ).join('')}
        </div>
      </div>
      <div class="reader-panel__section">
        <div class="panel-label">Type size</div>
        <div class="stepper">
          <button type="button" data-reader-font="-1" aria-label="Decrease type size">−</button>
          <output>${state.readerFontSize} px</output>
          <button type="button" data-reader-font="1" aria-label="Increase type size">+</button>
        </div>
      </div>
      <div class="reader-panel__section">
        <div class="panel-label">Line height</div>
        <div class="stepper">
          <button type="button" data-reader-line="-1" aria-label="Decrease line height">−</button>
          <output>${state.readerLineHeight.toFixed(2)}</output>
          <button type="button" data-reader-line="1" aria-label="Increase line height">+</button>
        </div>
      </div>
      <div class="reader-panel__section">
        <div class="panel-label">Reading mode</div>
        <button class="btn btn--outline" type="button" data-zen style="width: 100%; margin-top: 12px; border-color: var(--read-line); color: var(--read-ink)">Zen mode <span data-icon="zen"></span></button>
      </div>
    `;
    hydrateIcons(body);
  }
}

function openReaderPanel(mode) {
  if (state.readerPanel === mode) {
    closeReaderPanel();
    return;
  }
  state.readerPanel = mode;
  renderReaderPanel();
}

function closeReaderPanel() {
  state.readerPanel = null;
  $('#readerPanel').classList.remove('is-open');
  $$('[data-reader-panel]').forEach((button) => {
    if (!button.classList.contains('reader-note-pin')) button.setAttribute('aria-pressed', 'false');
  });
}

function setReaderTheme(theme) {
  state.readerTheme = theme;
  applyReaderSettings();
  if (state.readerPanel === 'style') renderReaderPanel();
}

function setReaderFontSize(size) {
  state.readerFontSize = Math.max(14, Math.min(28, size));
  applyReaderSettings();
  if (state.readerPanel === 'style') renderReaderPanel();
}

function openReader(id) {
  closeOverlays();
  state.readerBookId = id;
  go('reader');
  renderReader(id);
}

/* ---------- statistics ---------- */

function chartData(range) {
  if (range === 7) return DAILY_30.slice(-7);
  if (range === 90) {
    const older = Array.from({ length: 60 }, (_, i) => {
      const base = Math.sin((i + 3) * 1.7) * 18 + 20;
      return i % 9 === 0 ? 0 : Math.max(0, Math.round(base));
    });
    return [...older, ...DAILY_30];
  }
  return DAILY_30;
}

function renderChart(range = state.chartRange) {
  state.chartRange = range;
  const data = chartData(range);
  const max = Math.max(...data, 1);
  const end = new Date(2026, 11, 4);
  $('#barChart').innerHTML = data
    .map((value, index) => {
      const date = new Date(end);
      date.setDate(end.getDate() - (data.length - 1 - index));
      const d = date.toLocaleDateString('en-GB', { day: '2-digit', month: 'short' });
      const label = `${d} · ${value ? minutesLabel(value) : 'no reading'}`;
      return `<div class="bar" style="--h:${Math.max(1.5, (value / max) * 100)}%" title="${label}"><span>${label}</span></div>`;
    })
    .join('');
  $('#chartRangeLabel').textContent =
    range === 7 ? 'Last 7 days' : range === 90 ? 'Last 90 days' : 'Last 30 days';
  const start = new Date(end);
  start.setDate(end.getDate() - (data.length - 1));
  const fmt = (d) => d.toLocaleDateString('en-GB', { day: '2-digit', month: 'short' }).replace(/^0/, '');
  $('#chartAxisStart').textContent = fmt(start);
  $('#chartAxisEnd').textContent = fmt(end);
  $$('[data-range]').forEach((button) => {
    button.setAttribute('aria-pressed', String(Number(button.dataset.range) === range));
  });
}

function renderHeatmap() {
  const cells = [];
  for (let i = 0; i < 112; i += 1) {
    const value = Math.sin(i * 12.9898) * 43758.5453;
    const frac = value - Math.floor(value);
    const level = i % 7 === 0 && i % 3 === 0 ? 0 : frac > 0.82 ? 4 : frac > 0.6 ? 3 : frac > 0.34 ? 2 : frac > 0.12 ? 1 : 0;
    cells.push(`<i data-level="${level}" title="Week ${Math.floor(i / 7) + 1} · ${level ? level * 12 : 0} min"></i>`);
  }
  $('#heatmap').innerHTML = cells.join('');
}

function renderStats() {
  renderChart(state.chartRange);
  renderHeatmap();
  const maxPerBook = Math.max(...PER_BOOK.map((b) => b.minutes));
  $('#perBook').innerHTML = PER_BOOK.map(
    (b) => `<div class="per-book__row">
      <span class="per-book__title">${esc(b.title)}</span>
      <span class="per-book__bar"><span style="width:${(b.minutes / maxPerBook) * 100}%"></span></span>
      <span class="per-book__time">${minutesLabel(b.minutes)}</span>
    </div>`,
  ).join('');
  $('#sessions').innerHTML = SESSIONS.map(
    (s) => `<div class="session-row">
      <span>${s.date}</span>
      <b>${esc(s.book)}</b>
      <span>${s.minutes} min</span>
      <span>${s.pages} pp</span>
    </div>`,
  ).join('');
  $('#timeOfDay').innerHTML = TIME_OF_DAY.map(
    (t) => `<div class="per-book__row">
      <span class="per-book__title">${t.label} <span class="muted" style="font-family: var(--font-mono); font-size: 8px">${t.range}</span></span>
      <span class="per-book__bar"><span style="width:${t.percent}%"></span></span>
      <span class="per-book__time">${t.percent}%</span>
    </div>`,
  ).join('');
  $('#streakDays').innerHTML = Array.from(
    { length: 14 },
    (_, i) => `<i class="${i >= 2 ? 'is-on' : ''} ${i === 13 ? 'is-today' : ''}"></i>`,
  ).join('');
}

/* ---------- import ---------- */

function fileSize(bytes) {
  if (!bytes) return '0 KB';
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

function setPendingFile(name, size, format) {
  state.pendingFile = { name, size, format };
  $('#fileRow').classList.add('is-visible');
  $('#fileName').textContent = name;
  $('#fileType').textContent = format;
  $('#fileMeta').textContent = `${format} · ${fileSize(size)} · ready`;
  $('#importButton').disabled = false;
}

function clearPendingFile() {
  state.pendingFile = null;
  $('#fileRow').classList.remove('is-visible');
  $('#importButton').disabled = true;
  $('#importProgress span').style.width = '0%';
  $('#fileInput').value = '';
}

function openImport() {
  closeOverlays();
  chromeReset();
  $('#scrim').classList.add('is-open');
  $('#importModal').classList.add('is-open');
  document.body.classList.add('has-overlay');
}

function chromeReset() {
  $('#importModal').classList.remove('is-open');
  $('#detailDrawer').classList.remove('is-open');
  $('#scrim').classList.remove('is-open');
}

function importSample() {
  if (state.imported.includes('essays')) {
    toast('Essays is already in the library');
    closeOverlays();
    return;
  }
  const button = $('#importButton');
  button.disabled = true;
  button.textContent = 'Importing';
  const fill = $('#importProgress span');
  let progress = 0;
  const timer = setInterval(() => {
    progress = Math.min(100, progress + 12 + Math.random() * 18);
    fill.style.width = `${progress}%`;
    if (progress >= 100) {
      clearInterval(timer);
      const essays = {
        id: 'essays',
        title: 'Essays',
        author: 'Michel de Montaigne',
        status: 'unread',
        progress: 0,
        page: 0,
        total: 320,
        format: 'EPUB',
        size: '1.6 MB',
        year: '1580',
        cover: 'bars',
        lastRead: 8,
        lastLabel: 'just imported',
        blurb:
          'A self-portrait in fragments. Montaigne keeps asking the same question from different angles: what do I actually know about how to live?',
        reader: {
          chapter: 'Of the education of children',
          heading: 'I',
          paras: [
            'The greatest thing in the world is to know how to belong to oneself. We are all richer than we think, but we are taught to borrow our lives from other people.',
            'I study myself more than any other subject. It is a kind of metaphysics; it is also the most ordinary thing in the world.',
            'Let us learn to say “I do not know” without embarrassment, and to begin again from there.',
          ],
        },
        notes: [],
      };
      BOOKS.push(essays);
      state.imported.push('essays');
      closeOverlays();
      clearPendingFile();
      renderLibrary();
      go('library');
      toast('Imported Essays · hashed locally');
      button.textContent = 'Import';
      setTimeout(() => {
        button.disabled = true;
      }, 400);
    }
  }, 90);
}

function openSearch() {
  if (window.matchMedia('(max-width: 719px)').matches) {
    $('#mobileSearch').classList.add('is-open');
    $('#mobileSearchInput').value = state.query;
    renderMobileSearch(state.query);
    requestAnimationFrame(() => $('#mobileSearchInput').focus());
  } else {
    $('#librarySearch').focus();
    $('#librarySearch').select();
  }
}

function renderMobileSearch(query) {
  const q = query.trim().toLowerCase();
  const books = BOOKS.filter(
    (b) =>
      !q ||
      b.title.toLowerCase().includes(q) ||
      b.author.toLowerCase().includes(q) ||
      b.year.toLowerCase().includes(q),
  );
  $('#mobileSearchResults').innerHTML = books.length
    ? books
        .map(
          (b) => `<button class="mobile-search__result" type="button" data-open-book="${b.id}">
            <strong>${esc(b.title)}</strong>
            <span>${esc(b.author)} · ${b.progress}%</span>
          </button>`,
        )
        .join('')
    : `<div class="mobile-search__empty">No volumes match “${esc(query)}”</div>`;
}

/* ---------- sync ---------- */

function syncNow() {
  if (state.syncing) return;
  state.syncing = true;
  $$('[data-sync-now]').forEach((button) => button.classList.add('is-syncing'));
  $('#syncPanelState').textContent = 'Syncing';
  $('#serverStatus').textContent = 'Waking server · cold start';
  setTimeout(() => {
    state.syncing = false;
    $$('[data-sync-now]').forEach((button) => button.classList.remove('is-syncing'));
    $('#syncPanelState').textContent = 'Healthy';
    $('#serverStatus').textContent = 'Awake · ping 38 ms';
    $('#railSyncLabel').textContent = 'Synced just now';
    $('#lastSyncLabel').textContent = 'Just now · 0 conflicts';
    toast('Synced · 0 conflicts · server awake');
  }, 1400);
}

/* ---------- clock ---------- */

function tickClock() {
  const now = new Date();
  const label = now.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit', hour12: false });
  $('#railClock').textContent = label;
}

/* ---------- events ---------- */

document.addEventListener('click', (event) => {
  const target = event.target.closest(
    'button, [data-open-book], [data-open-reader], [data-open-import], [data-sync-now], [data-go], [data-close-overlays]',
  );
  if (!target) return;
  event.preventDefault();

  if (target.matches('[data-go]')) {
    go(target.dataset.go);
    return;
  }

  if (target.matches('[data-open-book]')) {
    openDetail(target.dataset.openBook);
    return;
  }

  if (target.matches('[data-open-import]')) {
    openImport();
    return;
  }

  if (target.matches('[data-sync-now]')) {
    syncNow();
    return;
  }

  if (target.matches('[data-close-overlays]')) {
    closeOverlays();
    return;
  }

  if (target.matches('[data-open-reader]')) {
    openReader(target.dataset.openReader);
    return;
  }

  if (target.matches('[data-detail-bookmark]')) {
    toast('Bookmarked · page ' + (getBook(target.dataset.detailBookmark)?.page || 1));
    return;
  }

  if (target.matches('[data-reader-panel]')) {
    openReaderPanel(target.dataset.readerPanel);
    return;
  }

  if (target.matches('[data-close-reader-panel]')) {
    closeReaderPanel();
    return;
  }

  if (target.matches('[data-zen]')) {
    state.zen = !state.zen;
    reader.classList.toggle('reader--zen', state.zen);
    const zenButtons = $$('[data-zen]');
    zenButtons.forEach((b) => b.setAttribute('aria-pressed', String(state.zen)));
    if (state.zen) closeReaderPanel();
    return;
  }

  if (target.matches('[data-theme-choice]')) {
    setReaderTheme(target.dataset.themeChoice);
    return;
  }

  if (target.matches('[data-font-size]')) {
    setReaderFontSize(Number(target.dataset.fontSize));
    return;
  }

  if (target.matches('[data-reader-font]')) {
    setReaderFontSize(state.readerFontSize + Number(target.dataset.readerFont) * 2);
    return;
  }

  if (target.matches('[data-reader-line]')) {
    state.readerLineHeight = Math.max(1.4, Math.min(2.2, state.readerLineHeight + Number(target.dataset.readerLine) * 0.1));
    reader.style.setProperty('--reader-line-height', String(state.readerLineHeight));
    renderReaderPanel();
    return;
  }

  if (target.matches('[data-range]')) {
    renderChart(Number(target.dataset.range));
    return;
  }

  if (target.matches('[data-toc-page]')) {
    const page = target.dataset.tocPage;
    toast(`Moved to page ${page}`);
    closeReaderPanel();
    return;
  }

  if (target.matches('[data-open-search]')) {
    openSearch();
    return;
  }

  if (target.matches('[data-close-search]')) {
    $('#mobileSearch').classList.remove('is-open');
    return;
  }

  if (target.matches('[data-clear-search]')) {
    state.query = '';
    state.filter = 'all';
    $('#librarySearch').value = '';
    $('#mobileSearchInput').value = '';
    $$('.chip').forEach((chip) => chip.setAttribute('aria-pressed', String(chip.dataset.filter === 'all')));
    renderLibrary();
    return;
  }

  if (target.matches('[data-use-sample]')) {
    setPendingFile('essays.epub', 1677722, 'EPUB');
    return;
  }

  if (target.matches('[data-remove-file]')) {
    clearPendingFile();
    return;
  }

  if (target.matches('[data-import-file]')) {
    importSample();
    return;
  }

  if (target.matches('[data-export]')) {
    toast('Export prepared · wise-export.json');
    return;
  }

  if (target.matches('[data-clear-cache]')) {
    toast('Cache cleared · book files kept');
    return;
  }

  if (target.matches('.toggle')) {
    const next = target.getAttribute('aria-checked') !== 'true';
    target.setAttribute('aria-checked', String(next));
    return;
  }

  if (target.closest('.segmented') && !target.closest('.segmented').querySelector('[data-range]')) {
    $$('button', target.closest('.segmented')).forEach((b) => b.setAttribute('aria-pressed', String(b === target)));
    return;
  }
});

document.addEventListener('change', (event) => {
  if (event.target.id === 'sortSelect') {
    state.sort = event.target.value;
    renderLibrary();
  }
});

document.addEventListener('input', (event) => {
  if (event.target.id === 'librarySearch') {
    state.query = event.target.value;
    if (state.screen !== 'library') go('library');
    renderLibrary();
    renderMobileSearch(state.query);
  }
  if (event.target.id === 'mobileSearchInput') {
    renderMobileSearch(event.target.value);
  }
  if (event.target.id === 'readerProgress') {
    const value = Number(event.target.value);
    const book = getBook(state.readerBookId);
    if (!book) return;
    book.progress = value;
    book.page = Math.round((value / 100) * book.total);
    if (value >= 100) book.status = 'finished';
    else if (value > 0 && book.status === 'unread') book.status = 'reading';
    $('#readerProgressFill').style.width = `${value}%`;
    $('#readerProgressLabel').textContent = `${Math.round(value)}%`;
    $('#readerPageLabel').textContent = `Page ${book.page} / ${book.total}`;
    $('#readerTimeLabel').textContent = `${minutesLabel(Math.max(1, Math.round((book.total - book.page) * 1.4)))} left`;
    const foot = $('.reader-page__foot span:last-child');
    if (foot) foot.textContent = `${book.page} / ${book.total}`;
  }
});

document.addEventListener('keydown', (event) => {
  const typing = ['INPUT', 'TEXTAREA', 'SELECT'].includes(document.activeElement?.tagName);
  if (event.key === 'Escape') {
    if ($('#mobileSearch').classList.contains('is-open')) {
      $('#mobileSearch').classList.remove('is-open');
      return;
    }
    if ($('#importModal').classList.contains('is-open') || $('#detailDrawer').classList.contains('is-open')) {
      closeOverlays();
      return;
    }
    if (state.readerPanel) {
      closeReaderPanel();
      return;
    }
    if (state.zen) {
      state.zen = false;
      reader.classList.remove('reader--zen');
      return;
    }
    if (state.screen === 'reader') {
      go('library');
    }
    return;
  }
  if (typing) return;
  if (event.key === '/' && state.screen !== 'reader') {
    event.preventDefault();
    openSearch();
    return;
  }
  if (event.key.toLowerCase() === 'z' && state.screen === 'reader') {
    state.zen = !state.zen;
    reader.classList.toggle('reader--zen', state.zen);
    $$('[data-zen]').forEach((b) => b.setAttribute('aria-pressed', String(state.zen)));
    return;
  }
  if (['1', '2', '3', '4'].includes(event.key) && state.screen !== 'reader') {
    const screens = ['library', 'reader', 'stats', 'settings'];
    go(screens[Number(event.key) - 1]);
  }
});

/* file import events */
const dropzone = $('#dropzone');
const fileInput = $('#fileInput');
dropzone.addEventListener('click', () => fileInput.click());
dropzone.addEventListener('keydown', (event) => {
  if (event.key === 'Enter' || event.key === ' ') {
    event.preventDefault();
    fileInput.click();
  }
});
fileInput.addEventListener('change', () => {
  const file = fileInput.files?.[0];
  if (!file) return;
  const ext = (file.name.split('.').pop() || '').toUpperCase();
  setPendingFile(file.name, file.size, ext === 'PDF' ? 'PDF' : 'EPUB');
});
['dragenter', 'dragover'].forEach((type) =>
  dropzone.addEventListener(type, (event) => {
    event.preventDefault();
    dropzone.classList.add('is-over');
  }),
);
['dragleave', 'drop'].forEach((type) =>
  dropzone.addEventListener(type, (event) => {
    event.preventDefault();
    dropzone.classList.remove('is-over');
  }),
);
dropzone.addEventListener('drop', (event) => {
  const file = event.dataTransfer?.files?.[0];
  if (!file) return;
  const ext = (file.name.split('.').pop() || '').toUpperCase();
  setPendingFile(file.name, file.size, ext === 'PDF' ? 'PDF' : 'EPUB');
});

/* init */
hydrateIcons();
renderLibrary();
renderStats();
renderReader('meditations');
applyReaderSettings();
go('library');
tickClock();
setInterval(tickClock, 30000);
