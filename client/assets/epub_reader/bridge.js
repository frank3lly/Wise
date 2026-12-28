import { makeBook } from '/assets/epub_reader/vendor/foliate/view.js'
import { Overlayer } from '/assets/epub_reader/vendor/foliate/overlayer.js'

const CHANNEL = 'wiseEpubBridge'
const SEARCH_COLOR = '#F2C94C'
const HIGHLIGHT_COLORS = {
    yellow: '#FFD400',
    green: '#00C853',
    blue: '#1E90FF',
    pink: '#FF2D8A',
    red: '#FF1744',
}
const HIGHLIGHT_OPACITY = {
    night: '1',
    light: '1',
    sepia: '1',
}
const HIGHLIGHT_BLEND_MODE = {
    night: 'screen',
    light: 'multiply',
    sepia: 'multiply',
}
const SECTION_CSP = [
    "default-src 'none'",
    "img-src 'self' blob: data:",
    "style-src 'self' blob: 'unsafe-inline'",
    "font-src 'self' blob: data:",
    "script-src 'none'",
    "object-src 'none'",
    "connect-src 'none'",
    "media-src 'none'",
    "frame-src 'none'",
].join('; ')

const MARGIN_PRESETS = {
    narrow: {
        paddingInline: 16,
        compactPaddingInline: 4,
        maxInlineSize: 760,
        gap: 6,
        compactGap: 1.5,
    },
    standard: {
        paddingInline: 32,
        compactPaddingInline: 10,
        maxInlineSize: 700,
        gap: 7,
        compactGap: 2,
    },
    wide: {
        paddingInline: 64,
        compactPaddingInline: 18,
        maxInlineSize: 640,
        gap: 8,
        compactGap: 2.5,
    },
}

// Phones need nearly full-width text. Zen trims the remaining page padding so
// the reading surface is all text with just enough room to avoid glyph clipping.
const COMPACT_VIEWPORT_EDGE = 600
const COMPACT_PAGE_MARGIN = 8
const DESKTOP_PAGE_MARGIN = 48
const ZEN_COMPACT_LAYOUT = { paddingInline: 4, gap: 1, margin: 2 }
const ZEN_DESKTOP_LAYOUT = { paddingInline: 12, gap: 3, margin: 12 }

function resolveLayout(style) {
    const preset = MARGIN_PRESETS[style.margin] ?? MARGIN_PRESETS.standard
    const compact = Math.min(window.innerWidth, window.innerHeight)
        <= COMPACT_VIEWPORT_EDGE
    if (style.zen) {
        return compact
            ? { ...preset, ...ZEN_COMPACT_LAYOUT }
            : { ...preset, ...ZEN_DESKTOP_LAYOUT }
    }
    if (!compact) {
        return {
            ...preset,
            paddingInline: preset.paddingInline,
            gap: preset.gap,
            margin: DESKTOP_PAGE_MARGIN,
        }
    }
    return {
        ...preset,
        paddingInline: preset.compactPaddingInline,
        gap: preset.compactGap,
        margin: COMPACT_PAGE_MARGIN,
    }
}

const THEMES = {
    night: {
        background: '#0A0A0A',
        text: '#E8E4D8',
        muted: '#8A8A8A',
        line: '#262626',
        link: '#8A8A8A',
    },
    light: {
        background: '#FFFFFF',
        text: '#111111',
        muted: '#6F6F6F',
        line: '#D8D8D8',
        link: '#6F6F6F',
    },
    sepia: {
        background: '#F3E9D6',
        text: '#2A2118',
        muted: '#7B6A54',
        line: '#D8C7AA',
        link: '#7B6A54',
    },
}

const defaultStyle = () => ({
    fontSize: 19,
    lineHeight: 1.85,
    margin: 'standard',
    fontFamily: 'Literata',
    themeName: 'night',
    theme: { ...THEMES.night },
    zen: false,
})

let view = null
let book = null
let currentStyle = defaultStyle()
let annotations = new Map()
let annotationsByRange = new Map()
let searchGeneration = 0
let activeSearchQuery = null
let searchResults = []
let lastSelection = { text: '', cfi: null, cfiRange: null, sectionIndex: null }
let lastStableCfi = null
let estimatedBookPageCount = null
let bookPageEstimateSection = null
let bookPageEstimateLocalCount = null
const CUSTOM_SELECTION_ENABLED = /Android/i.test(navigator.userAgent || '')
let customSelection = null
let desktopSelectionDrag = null
let lastPointerEdgeState = null
let chapterLabelCache = new Map()
let selectionAutoScroll = null
let desktopSelectionAutoScroll = null

function emit(type, payload = {}) {
    const message = { type, ...payload }
    try {
        const encoded = JSON.stringify(message)
        if (window.flutter_inappwebview?.callHandler) {
            window.flutter_inappwebview.callHandler(CHANNEL, encoded)
        } else {
            console.log('wise-epub-event', encoded)
        }
    } catch (error) {
        console.error('epub bridge emit failed', error)
    }
}

function fail(command, error) {
    emit('error', {
        command: command ?? null,
        message: error instanceof Error ? error.message : String(error),
    })
}

function isSafeColor(value, fallback) {
    return typeof value === 'string' && /^#[0-9a-fA-F]{3,8}$/.test(value)
        ? value
        : fallback
}

function resolveHighlightColor(value, fallback = SEARCH_COLOR) {
    if (typeof value === 'string' && Object.hasOwn(HIGHLIGHT_COLORS, value)) {
        return HIGHLIGHT_COLORS[value]
    }
    return isSafeColor(value, fallback)
}

function normalizeAnnotation(record) {
    if (!record || typeof record !== 'object') return null
    const id = typeof record.id === 'string' ? record.id.trim() : ''
    const cfiRange = typeof record.cfiRange === 'string' ? record.cfiRange.trim() : ''
    if (!id || !cfiRange.startsWith('epubcfi(')) return null
    return {
        id,
        cfiRange,
        color: resolveHighlightColor(record.color, HIGHLIGHT_COLORS.yellow),
        note: typeof record.note === 'string' && record.note.length
            ? record.note
            : null,
    }
}

function themeFrom(value, fallbackName = 'night') {
    const palette = THEMES[value?.name ?? fallbackName] ?? THEMES.night
    const source = value ?? palette
    return {
        name: value?.name ?? fallbackName,
        background: isSafeColor(source.background, palette.background),
        text: isSafeColor(source.text, palette.text),
        muted: isSafeColor(source.muted, palette.muted),
        line: isSafeColor(source.line, palette.line),
        link: isSafeColor(source.link, palette.link),
    }
}

function sanitizeHtmlDocument(source, mediaType) {
    const parser = new DOMParser()
    let doc = parser.parseFromString(source, mediaType)
    if (mediaType === 'application/xhtml+xml'
        && (doc.querySelector('parsererror') || !doc.documentElement?.namespaceURI)) {
        doc = parser.parseFromString(source, 'text/html')
    }

    for (const element of doc.querySelectorAll('script, iframe, object, embed, applet, frame, frameset')) {
        element.remove()
    }

    for (const element of doc.querySelectorAll('*')) {
        for (const attribute of [...element.attributes]) {
            const name = attribute.name.toLowerCase()
            if (name.startsWith('on')) {
                element.removeAttribute(attribute.name)
                continue
            }
            if ((name === 'href' || name === 'src' || name === 'xlink:href'
                    || name === 'action' || name === 'formaction' || name === 'poster'
                    || name === 'data')
                && /^\s*(?:javascript|vbscript):/i.test(attribute.value)) {
                element.removeAttribute(attribute.name)
            }
        }
    }

    let head = doc.head ?? doc.querySelector('head')
    if (!head && doc.documentElement) {
        head = doc.createElementNS(
            doc.documentElement.namespaceURI || 'http://www.w3.org/1999/xhtml',
            'head',
        )
        doc.documentElement.prepend(head)
    }
    if (head) {
        for (const existing of head.querySelectorAll(
            'meta[http-equiv="Content-Security-Policy" i]')) {
            existing.remove()
        }
        const meta = doc.createElementNS(
            doc.documentElement?.namespaceURI || 'http://www.w3.org/1999/xhtml',
            'meta',
        )
        meta.setAttribute('http-equiv', 'Content-Security-Policy')
        meta.setAttribute('content', SECTION_CSP)
        head.prepend(meta)
    }

    if (doc.contentType === 'text/html') {
        return `<!doctype html>${doc.documentElement.outerHTML}`
    }
    return new XMLSerializer().serializeToString(doc)
}

function installBookSecurity(nextBook) {
    const target = nextBook?.transformTarget
    if (!target) return
    target.addEventListener('load', event => {
        const detail = event.detail
        if (!detail) return
        const scriptLike = detail.isScript === true
            || (typeof detail.type === 'string'
                && /\/(x-)?(javascript|ecmascript)/i.test(detail.type))
        if (scriptLike) detail.allow = false
    })
    target.addEventListener('data', event => {
        const detail = event.detail
        if (!detail) return
        const type = detail.type
        if (typeof type === 'string'
            && (type === 'application/xhtml+xml' || type === 'text/html')) {
            detail.data = Promise.resolve(detail.data)
                .then(source => sanitizeHtmlDocument(String(source), type))
                .catch(error => {
                    console.error('epub sanitize failed', error)
                    return ''
                })
        }
    })
}

function formatLanguageMap(value) {
    if (!value) return ''
    if (typeof value === 'string') return value
    if (typeof value === 'object') {
        const keys = Object.keys(value)
        if (!keys.length) return ''
        return formatLanguageMap(value[keys[0]])
    }
    return String(value)
}

function formatContributor(value) {
    if (!value) return ''
    if (typeof value === 'string') return value
    if (Array.isArray(value)) {
        return value.map(formatContributor).filter(Boolean).join(', ')
    }
    if (typeof value === 'object') return formatLanguageMap(value.name)
    return String(value)
}

function serializeToc(items) {
    if (!Array.isArray(items)) return []
    return items.map(item => ({
        label: typeof item?.label === 'string' ? item.label : '',
        href: typeof item?.href === 'string' ? item.href : null,
        children: serializeToc(item?.subitems ?? []),
    }))
}

function bookMetadata(targetBook) {
    const metadata = targetBook?.metadata ?? {}
    return {
        title: formatLanguageMap(metadata.title),
        author: formatContributor(metadata.author),
        language: typeof metadata.language === 'string'
            ? metadata.language
            : formatLanguageMap(metadata.language),
        sectionCount: targetBook?.sections?.length ?? 0,
    }
}

function buildStyleCss(style, preset) {
    const fontBase = new URL('/assets/fonts/', location.origin).href
    const regular = `${fontBase}Literata-Regular.ttf`
    const italic = `${fontBase}Literata-Italic.ttf`
    const fontFamily = /^[A-Za-z0-9 _-]+$/.test(style.fontFamily)
        ? style.fontFamily
        : 'Literata'
    const theme = style.theme
    return `
@font-face {
  font-family: 'Literata';
  font-style: normal;
  font-weight: 400;
  src: url("${regular}") format("truetype");
}
@font-face {
  font-family: 'Literata';
  font-style: italic;
  font-weight: 400;
  src: url("${italic}") format("truetype");
}
html {
  background: ${theme.background} !important;
  color: ${theme.text} !important;
  --overlayer-highlight-opacity: ${HIGHLIGHT_OPACITY[style.themeName] ?? HIGHLIGHT_OPACITY.night} !important;
  --overlayer-highlight-blend-mode: ${HIGHLIGHT_BLEND_MODE[style.themeName] ?? HIGHLIGHT_BLEND_MODE.night} !important;
}
body {
  background: ${theme.background} !important;
  color: ${theme.text} !important;
  font-family: '${fontFamily}', Literata, Georgia, serif !important;
  font-size: ${style.fontSize}px !important;
  line-height: ${style.lineHeight} !important;
  padding-left: ${preset.paddingInline}px !important;
  padding-right: ${preset.paddingInline}px !important;
  margin-left: 0 !important;
  margin-right: 0 !important;
}
body, body * {
  color: ${theme.text} !important;
}
p, li, blockquote, dd, dt, div, span {
  line-height: ${style.lineHeight} !important;
}
a:link, a:visited, a:link *, a:visited * {
  color: ${theme.link} !important;
}
hr, table, td, th {
  border-color: ${theme.line} !important;
}
blockquote, blockquote *, figcaption, figcaption * {
  color: ${theme.muted} !important;
}
::selection {
  background: ${theme.muted} !important;
  color: ${theme.background} !important;
}
`
}

function normalizeStyle(input) {
    const style = defaultStyle()
    if (input == null) return style
    if (typeof input !== 'object') throw new Error('Style payload must be an object.')
    if (input.fontSize != null) {
        const fontSize = Number(input.fontSize)
        if (!Number.isFinite(fontSize) || fontSize < 14 || fontSize > 28) {
            throw new Error('fontSize must be between 14 and 28.')
        }
        style.fontSize = fontSize
    }
    if (input.lineHeight != null) {
        const lineHeight = Number(input.lineHeight)
        if (!Number.isFinite(lineHeight) || lineHeight < 1.3 || lineHeight > 2.2) {
            throw new Error('lineHeight must be between 1.3 and 2.2.')
        }
        style.lineHeight = lineHeight
    }
    if (input.margin != null) {
        if (!(input.margin in MARGIN_PRESETS)) {
            throw new Error('margin must be narrow, standard or wide.')
        }
        style.margin = input.margin
    }
    if (input.fontFamily != null) {
        if (typeof input.fontFamily !== 'string' || !input.fontFamily.trim()) {
            throw new Error('fontFamily must be a non-empty string.')
        }
        style.fontFamily = input.fontFamily.trim()
    }
    if (input.theme != null) {
        if (typeof input.theme !== 'object') {
            throw new Error('theme must be an object.')
        }
        style.theme = themeFrom(input.theme)
        style.themeName = input.theme.name ?? style.themeName
    }
    if (input.zen != null) {
        if (typeof input.zen !== 'boolean') {
            throw new Error('zen must be a boolean.')
        }
        style.zen = input.zen
    }
    return style
}

function applyStyleToRenderer(style) {
    const layout = resolveLayout(style)
    // The overlayer lives in the bridge page's shadow DOM, not in the section
    // iframe, so its theme-appropriate opacity variable belongs on this root.
    document.documentElement.style.setProperty(
        '--overlayer-highlight-opacity',
        HIGHLIGHT_OPACITY[style.themeName] ?? HIGHLIGHT_OPACITY.night,
    )
    document.documentElement.style.setProperty(
        '--overlayer-highlight-blend-mode',
        HIGHLIGHT_BLEND_MODE[style.themeName] ?? HIGHLIGHT_BLEND_MODE.night,
    )
    const renderer = view?.renderer
    if (renderer) {
        renderer.setAttribute('gap', `${layout.gap}%`)
        renderer.setAttribute('margin', `${layout.margin}px`)
        renderer.setAttribute('max-inline-size', `${layout.maxInlineSize}px`)
        renderer.setStyles?.(buildStyleCss(style, layout))
        renderer.render?.()
    }
    const background = style.theme.background
    document.documentElement.style.background = background
    document.body.style.background = background
}

const EMPTY_SELECTION = Object.freeze({
    text: '',
    cfi: null,
    cfiRange: null,
    sectionIndex: null,
})
const SELECTION_REJECTED_MESSAGE = 'Select text within one chapter to highlight it.'

function sameSelection(a, b) {
    return a?.text === b?.text
        && a?.cfi === b?.cfi
        && a?.cfiRange === b?.cfiRange
        && a?.sectionIndex === b?.sectionIndex
}

function clearSelectionState(emitEvent = true) {
    stopSelectionAutoScroll()
    const previous = lastSelection
    const hadSelection = previous.text !== ''
        || previous.cfiRange != null
        || previous.cfi != null
        || previous.sectionIndex != null
    lastSelection = { ...EMPTY_SELECTION }
    if (emitEvent && hadSelection) emit('selection', lastSelection)
}

function selectionForRange(doc, sectionIndex, range) {
    if (!Number.isInteger(sectionIndex) || sectionIndex < 0) {
        return { ...EMPTY_SELECTION }
    }
    if (!range || range.collapsed) return { ...EMPTY_SELECTION }
    const body = doc?.body
    if (!body || !body.contains(range.commonAncestorContainer)) {
        return { ...EMPTY_SELECTION }
    }
    const text = range.toString()
    if (!text.trim()) {
        return { ...EMPTY_SELECTION }
    }
    if (!view) return { ...EMPTY_SELECTION }
    try {
        const cfiRange = view.getCFI(sectionIndex, range)
        const startRange = range.cloneRange()
        startRange.collapse(true)
        const cfi = view.getCFI(sectionIndex, startRange)
        if (typeof cfiRange !== 'string' || !cfiRange.startsWith('epubcfi(')) {
            return { ...EMPTY_SELECTION }
        }
        if (typeof cfi !== 'string' || !cfi.startsWith('epubcfi(')) {
            return { ...EMPTY_SELECTION }
        }
        return { text, cfi, cfiRange, sectionIndex }
    } catch {
        return { ...EMPTY_SELECTION }
    }
}

function selectionForDocument(doc, sectionIndex) {
    if (!Number.isInteger(sectionIndex) || sectionIndex < 0) {
        return { ...EMPTY_SELECTION }
    }
    const selection = doc?.getSelection()
    if (!selection || selection.rangeCount === 0 || selection.isCollapsed) {
        return { ...EMPTY_SELECTION }
    }
    // A selection that cannot be represented as one range inside one rendered
    // section would otherwise create a partial highlight.
    if (selection.rangeCount > 1) {
        return {
            ...EMPTY_SELECTION,
            rejected: SELECTION_REJECTED_MESSAGE,
        }
    }
    const range = selection.getRangeAt(0)
    const next = selectionForRange(doc, sectionIndex, range)
    if (!next.text || next.rejected) return next
    const layout = selectionLayout(doc, range, false)
    return layout ? { ...next, layout } : next
}

function selectionLayout(doc, range, customSelection = false) {
    const frameElement = doc?.defaultView?.frameElement
    let offsetX = 0
    let offsetY = 0
    if (frameElement) {
        try {
            const frameRect = frameElement.getBoundingClientRect()
            offsetX = frameRect.left
            offsetY = frameRect.top
        } catch {
            // Fall back to iframe-local coordinates.
        }
    }
    const rawRects = Array.from(range.getClientRects())
        .filter(rect => rect.width > 1 && rect.height > 1)
        .map(rect => ({
            left: rect.left + offsetX,
            top: rect.top + offsetY,
            width: rect.width,
            height: rect.height,
        }))
    if (rawRects.length === 0) return null
    const width = window.innerWidth
    const height = window.innerHeight
    const visible = rawRects.filter(rect =>
        rect.left < width && rect.left + rect.width > 0
        && rect.top < height && rect.top + rect.height > 0)
    const boxes = visible.length ? visible : rawRects
    const first = rawRects[0]
    const last = rawRects[rawRects.length - 1]
    const clamp = point => ({
        x: Math.max(0, Math.min(width, point.x)),
        y: Math.max(0, Math.min(height, point.y)),
    })
    return {
        boxes: boxes.map(rect => ({
            left: rect.left,
            top: rect.top,
            width: rect.width,
            height: rect.height,
        })),
        start: clamp({ x: first.left, y: first.top + first.height }),
        end: clamp({ x: last.left + last.width, y: last.top + last.height }),
        viewport: { width, height },
        customSelection,
    }
}

function emitCustomSelection(force = false) {
    if (!customSelection) return
    const { doc, sectionIndex, range } = customSelection
    const next = selectionForRange(doc, sectionIndex, range)
    if (next.rejected) {
        clearCustomSelection(false)
        clearSelectionState(true)
        emit('selectionRejected', { message: next.rejected })
        return
    }
    if (!next.text || !next.cfi || !next.cfiRange) {
        clearCustomSelection(true)
        return
    }
    if (!force && sameSelection(next, lastSelection)) return
    lastSelection = next
    const layout = selectionLayout(doc, range, true)
    emit('selection', layout ? { ...next, layout } : next)
}

function setCustomSelection(doc, sectionIndex, range) {
    stopSelectionAutoScroll()
    customSelection = {
        doc,
        sectionIndex,
        range,
        edgeLatch: null,
        pushX: 0,
        pushY: 0,
        lastPointer: null,
    }
    emitCustomSelection(true)
}

function stopSelectionAutoScroll() {
    if (selectionAutoScroll?.timer != null) {
        clearTimeout(selectionAutoScroll.timer)
    }
    selectionAutoScroll = null
}

function stopDesktopSelectionAutoScroll() {
    if (desktopSelectionAutoScroll?.timer != null) {
        clearTimeout(desktopSelectionAutoScroll.timer)
    }
    desktopSelectionAutoScroll = null
}

async function ensureSelectionScrollFlow() {
    const renderer = view?.renderer
    if (!renderer?.setSelectionScrollMode) return false
    if (renderer.selectionScrolling) return true
    try {
        return await renderer.setSelectionScrollMode(true)
    } catch {
        return false
    }
}

async function leaveSelectionScrollFlow() {
    stopSelectionAutoScroll()
    stopDesktopSelectionAutoScroll()
    const renderer = view?.renderer
    if (!renderer?.setSelectionScrollMode || !renderer.selectionScrolling) return
    try {
        await renderer.setSelectionScrollMode(false)
    } catch {
        // A closing view may already be gone.
    }
}

async function scrollSelectionStep(direction, distance = 0) {
    const renderer = view?.renderer
    if (!renderer?.scrollForSelection) return false
    try {
        return await renderer.scrollForSelection(direction, distance)
    } catch {
        return false
    }
}

function forwardPointerEdge(event, doc = null) {
    if (!event || desktopSelectionDrag) return
    if (event.pointerType && event.pointerType !== 'mouse') return
    const height = window.innerHeight
    if (!height) return
    let y = Number(event.clientY)
    if (!Number.isFinite(y)) return
    if (doc) {
        try {
            const frameElement = doc.defaultView?.frameElement
            if (frameElement) {
                y += frameElement.getBoundingClientRect().top
            }
        } catch {
            // Use iframe-local coordinates when the frame is unavailable.
        }
    }
    const top = y <= 72
    const bottom = y >= height - 96
    const edge = top ? 'top' : bottom ? 'bottom' : 'none'
    if (edge === lastPointerEdgeState) return
    lastPointerEdgeState = edge
    emit('pointerEdge', { edge })
}

function clearCustomSelection(emitEvent = true) {
    customSelection = null
    stopSelectionAutoScroll()
    if (emitEvent) clearSelectionState(true)
    void leaveSelectionScrollFlow()
}

function comparePoints(doc, nodeA, offsetA, nodeB, offsetB) {
    const a = doc.createRange()
    a.setStart(nodeA, offsetA)
    a.collapse(true)
    const b = doc.createRange()
    b.setStart(nodeB, offsetB)
    b.collapse(true)
    return a.compareBoundaryPoints(Range.START_TO_START, b)
}

function careRangeAtPoint(doc, x, y) {
    if (typeof doc.caretRangeFromPoint === 'function') {
        return doc.caretRangeFromPoint(x, y)
    }
    if (typeof doc.caretPositionFromPoint === 'function') {
        const position = doc.caretPositionFromPoint(x, y)
        if (!position) return null
        const range = doc.createRange()
        range.setStart(position.offsetNode, position.offset)
        range.collapse(true)
        return range
    }
    return null
}

function updateCustomSelectionFromPointer(handle, x, y, emit = true) {
    if (!customSelection) return false
    const { doc } = customSelection
    const frameElement = doc?.defaultView?.frameElement
    if (!frameElement) return false
    let frameRect
    try {
        frameRect = frameElement.getBoundingClientRect()
    } catch {
        return false
    }
    const frameWidth = frameElement.clientWidth || window.innerWidth
    const frameHeight = frameElement.clientHeight || window.innerHeight
    const localX = Math.max(0, Math.min(frameWidth - 1, x - frameRect.left))
    const localY = Math.max(0, Math.min(frameHeight - 1, y - frameRect.top))
    const caret = careRangeAtPoint(doc, localX, localY)
    if (!caret) return false
    const old = customSelection.range
    const next = doc.createRange()
    if (handle === 'start') {
        if (comparePoints(
            doc,
            caret.startContainer,
            caret.startOffset,
            old.endContainer,
            old.endOffset,
        ) > 0) return false
        next.setStart(caret.startContainer, caret.startOffset)
        next.setEnd(old.endContainer, old.endOffset)
    } else {
        if (comparePoints(
            doc,
            caret.startContainer,
            caret.startOffset,
            old.startContainer,
            old.startOffset,
        ) < 0) return false
        next.setStart(old.startContainer, old.startOffset)
        next.setEnd(caret.startContainer, caret.startOffset)
    }
    if (next.collapsed) return false
    customSelection.range = next
    if (emit) emitCustomSelection(true)
    return true
}

function startSelectionAutoScroll(handle, direction) {
    if (!customSelection) return
    if (selectionAutoScroll
        && selectionAutoScroll.handle === handle
        && selectionAutoScroll.direction === direction) {
        return
    }
    stopSelectionAutoScroll()
    const state = {
        handle,
        direction,
        timer: null,
        lastTime: performance.now(),
        lastEmit: 0,
    }
    selectionAutoScroll = state
    const step = async () => {
        if (!customSelection || selectionAutoScroll !== state) return
        const now = performance.now()
        const dt = Math.min(64, Math.max(0, now - state.lastTime))
        state.lastTime = now
        const pointer = customSelection.lastPointer
        if (!pointer) {
            stopSelectionAutoScroll()
            return
        }
        const moved = await scrollSelectionStep(
            state.direction,
            Math.max(0.5, 380 * dt / 1000),
        )
        if (!customSelection || selectionAutoScroll !== state) return
        if (!moved) {
            stopSelectionAutoScroll()
            return
        }
        const emit = now - state.lastEmit >= 32
        if (emit) state.lastEmit = now
        updateCustomSelectionFromPointer(
            state.handle,
            pointer.x,
            pointer.y,
            emit,
        )
        state.timer = setTimeout(step, 16)
    }
    state.timer = setTimeout(step, 16)
}

async function adjustCustomSelection(
    handle,
    x,
    y,
    allowPageTurn = true,
) {
    if (!customSelection) return
    if (handle !== 'start' && handle !== 'end') return
    if (!Number.isFinite(x) || !Number.isFinite(y)) return
    const height = window.innerHeight
    const pointer = { x, y }
    customSelection.lastPointer = pointer
    if (!allowPageTurn) {
        stopSelectionAutoScroll()
        updateCustomSelectionFromPointer(handle, x, y, true)
        return
    }
    const scrollEdge = Math.max(28, Math.min(56, height * 0.06))
    const direction = handle === 'end' && y >= height - scrollEdge
        ? 1
        : handle === 'start' && y <= scrollEdge
            ? -1
            : 0
    if (direction === 0) {
        stopSelectionAutoScroll()
        updateCustomSelectionFromPointer(handle, x, y, true)
        return
    }
    await ensureSelectionScrollFlow()
    if (!customSelection || customSelection.lastPointer !== pointer) return
    startSelectionAutoScroll(handle, direction)
    updateCustomSelectionFromPointer(handle, x, y, true)
}

function updateDesktopSelection(doc, sectionIndex, startNode, startOffset, endNode, endOffset) {
    const range = doc.createRange()
    range.setStart(startNode, startOffset)
    range.setEnd(endNode, endOffset)
    const selection = doc.getSelection()
    if (!selection) return
    selection.removeAllRanges()
    selection.addRange(range)
    handleSelectionChange(doc, sectionIndex)
}

function applyDesktopSelectionFromPointer(drag, direction) {
    const { doc, sectionIndex } = drag
    const selection = doc.getSelection()
    if (!selection || selection.rangeCount === 0 || selection.isCollapsed) {
        return false
    }
    const frameElement = doc.defaultView?.frameElement
    if (!frameElement) return false
    let frameRect
    try {
        frameRect = frameElement.getBoundingClientRect()
    } catch {
        return false
    }
    const frameWidth = frameElement.clientWidth || window.innerWidth
    const frameHeight = frameElement.clientHeight || window.innerHeight
    const localX = Math.max(
        0,
        Math.min(frameWidth - 1, drag.outerX - frameRect.left),
    )
    const localY = Math.max(
        0,
        Math.min(frameHeight - 1, drag.outerY - frameRect.top),
    )
    const caret = careRangeAtPoint(doc, localX, localY)
    if (!caret) return false
    const range = selection.getRangeAt(0)
    const anchorNode = direction > 0
        ? range.startContainer : range.endContainer
    const anchorOffset = direction > 0
        ? range.startOffset : range.endOffset
    if (direction > 0) {
        if (comparePoints(
            doc,
            caret.startContainer,
            caret.startOffset,
            anchorNode,
            anchorOffset,
        ) < 0) return false
        updateDesktopSelection(
            doc,
            sectionIndex,
            anchorNode,
            anchorOffset,
            caret.startContainer,
            caret.startOffset,
        )
    } else {
        if (comparePoints(
            doc,
            caret.startContainer,
            caret.startOffset,
            anchorNode,
            anchorOffset,
        ) > 0) return false
        updateDesktopSelection(
            doc,
            sectionIndex,
            caret.startContainer,
            caret.startOffset,
            anchorNode,
            anchorOffset,
        )
    }
    return true
}

function startDesktopSelectionAutoScroll(drag, direction) {
    if (desktopSelectionAutoScroll?.drag === drag
        && desktopSelectionAutoScroll.direction === direction) {
        return
    }
    stopDesktopSelectionAutoScroll()
    const state = {
        drag,
        direction,
        timer: null,
        lastTime: performance.now(),
        lastEmit: 0,
    }
    desktopSelectionAutoScroll = state
    const step = async () => {
        if (desktopSelectionDrag !== drag || desktopSelectionAutoScroll !== state) {
            return
        }
        const now = performance.now()
        const dt = Math.min(64, Math.max(0, now - state.lastTime))
        state.lastTime = now
        const moved = await scrollSelectionStep(
            state.direction,
            Math.max(0.5, 380 * dt / 1000),
        )
        if (desktopSelectionDrag !== drag || desktopSelectionAutoScroll !== state) {
            return
        }
        if (!moved) {
            stopDesktopSelectionAutoScroll()
            return
        }
        if (now - state.lastEmit >= 32) {
            state.lastEmit = now
            applyDesktopSelectionFromPointer(drag, state.direction)
        }
        state.timer = setTimeout(step, 16)
    }
    state.timer = setTimeout(step, 16)
}

async function handleDesktopSelectionMove(drag, event) {
    if (desktopSelectionDrag !== drag) return
    const { doc } = drag
    const selection = doc.getSelection()
    if (!selection || selection.rangeCount === 0 || selection.isCollapsed) {
        stopDesktopSelectionAutoScroll()
        return
    }
    const frameElement = doc.defaultView?.frameElement
    if (!frameElement) return
    const frameRect = frameElement.getBoundingClientRect()
    const outerX = frameRect.left + event.clientX
    const outerY = frameRect.top + event.clientY
    drag.outerX = outerX
    drag.outerY = outerY
    const height = window.innerHeight
    const scrollEdge = Math.max(24, Math.min(48, height * 0.05))
    const direction = outerY >= height - scrollEdge
        ? 1
        : outerY <= scrollEdge ? -1 : 0
    if (direction === 0) {
        stopDesktopSelectionAutoScroll()
        return
    }
    await ensureSelectionScrollFlow()
    if (desktopSelectionDrag !== drag) return
    startDesktopSelectionAutoScroll(drag, direction)
    applyDesktopSelectionFromPointer(drag, direction)
}

function attachDesktopSelectionHandlers(doc, sectionIndex) {
    if (CUSTOM_SELECTION_ENABLED) return
    doc.addEventListener('pointerdown', event => {
        if (event.pointerType && event.pointerType !== 'mouse') return
        if (event.button !== 0) return
        stopDesktopSelectionAutoScroll()
        let outerX = event.clientX
        let outerY = event.clientY
        try {
            const frameRect = doc.defaultView?.frameElement
                ?.getBoundingClientRect()
            if (frameRect) {
                outerX += frameRect.left
                outerY += frameRect.top
            }
        } catch {
            // Fall back to iframe-local coordinates.
        }
        desktopSelectionDrag = {
            doc,
            sectionIndex,
            pointerId: event.pointerId,
            outerX,
            outerY,
        }
    })
    doc.addEventListener('pointermove', event => {
        const drag = desktopSelectionDrag
        if (!drag || drag.doc !== doc || drag.pointerId !== event.pointerId) {
            return
        }
        if ((event.buttons & 1) === 0) return
        void handleDesktopSelectionMove(drag, event)
    })
    const finish = event => {
        if (
            desktopSelectionDrag
            && desktopSelectionDrag.doc === doc
            && desktopSelectionDrag.pointerId === event.pointerId
        ) {
            stopDesktopSelectionAutoScroll()
            desktopSelectionDrag = null
        }
    }
    doc.addEventListener('pointerup', finish)
    doc.addEventListener('pointercancel', finish)
}

function handleSelectionChange(doc, sectionIndex) {
    if (CUSTOM_SELECTION_ENABLED) {
        if (customSelection) return
        const selection = doc?.getSelection()
        if (!selection || selection.rangeCount === 0 || selection.isCollapsed) {
            return
        }
        if (selection.rangeCount > 1) {
            selection.removeAllRanges()
            clearSelectionState(true)
            emit('selectionRejected', { message: SELECTION_REJECTED_MESSAGE })
            return
        }
        const range = selection.getRangeAt(0)
        const next = selectionForRange(doc, sectionIndex, range)
        if (next.rejected) {
            selection.removeAllRanges()
            clearSelectionState(true)
            emit('selectionRejected', { message: next.rejected })
            return
        }
        if (!next.text || !next.cfi || !next.cfiRange) {
            selection.removeAllRanges()
            return
        }
        const cloned = range.cloneRange()
        customSelection = {
            doc,
            sectionIndex,
            range: cloned,
            edgeLatch: null,
            pushX: 0,
            pushY: 0,
            lastPointer: null,
        }
        selection.removeAllRanges()
        emitCustomSelection(true)
        return
    }
    const next = selectionForDocument(doc, sectionIndex)
    if (next.rejected) {
        clearSelectionState(true)
        emit('selectionRejected', { message: next.rejected })
        void leaveSelectionScrollFlow()
        return
    }
    if (sameSelection(next, lastSelection)) return
    lastSelection = next
    emit('selection', next)
    if (!next.text && !next.cfi && !next.cfiRange) {
        void leaveSelectionScrollFlow()
    }
}

async function clearActiveSelection() {
    stopSelectionAutoScroll()
    stopDesktopSelectionAutoScroll()
    desktopSelectionDrag = null
    if (customSelection) {
        customSelection = null
        clearSelectionState(true)
        await leaveSelectionScrollFlow()
        return
    }
    if (lastSelection.text || lastSelection.cfi || lastSelection.cfiRange) {
        if (view) {
            try {
                view.deselect()
            } catch {
                // A disappearing view can already be gone during chapter loads.
            }
        }
        clearSelectionState(true)
    }
    await leaveSelectionScrollFlow()
}

function handleRelocate(event) {
    const detail = event.detail ?? {}
    let cfi = typeof detail.cfi === 'string' ? detail.cfi : null
    if (!cfi) return
    const range = detail.range
    const sectionIndex = detail.section?.current ?? 0
    if (view && range && typeof range.cloneRange === 'function') {
        try {
            const start = range.cloneRange()
            start.collapse(true)
            // The engine's visible range can begin on the whitespace at the end
            // of the previous page. Move onto the first visible character so
            // the saved collapsed CFI restores the same page.
            const node = start.startContainer
            if (node?.nodeType === 3) {
                const text = node.nodeValue ?? ''
                let offset = start.startOffset
                while (offset < text.length && /\s/.test(text[offset])) offset++
                if (offset > start.startOffset && offset < text.length) {
                    start.setStart(node, offset)
                    start.collapse(true)
                }
            }
            cfi = view.getCFI(sectionIndex, start)
        } catch {
            // Keep the engine's range CFI if collapsing is not possible.
        }
    }
    lastStableCfi = cfi
    const fraction = Number(detail.fraction)
    const safeFraction = Number.isFinite(fraction)
        ? Math.max(0, Math.min(1, fraction))
        : 0
    const localPage = Number(detail.page)
    const localPageCount = Number(detail.pageCount)
    const hasLocalPages =
        Number.isInteger(localPage) && localPage >= 1
        && Number.isInteger(localPageCount) && localPageCount >= 1
    const shouldEstimateBookPages =
        hasLocalPages
        && localPageCount >= 2
        && estimatedBookPageCount == null
    if (shouldEstimateBookPages) {
        try {
            const fractions = view?.getSectionFractions?.() ?? []
            const start = fractions[sectionIndex] ?? 0
            const end = fractions[sectionIndex + 1] ?? 1
            const weight = end - start
            if (weight > 0) {
                const candidate = Math.round(localPageCount / weight)
                if (Number.isFinite(candidate) && candidate >= localPageCount) {
                    estimatedBookPageCount = candidate
                    bookPageEstimateSection = sectionIndex
                    bookPageEstimateLocalCount = localPageCount
                }
            }
        } catch {
            // Keep local section pages when the section map is unavailable.
        }
    }
    let page = null
    let pageCount = null
    if (hasLocalPages) {
        const total = estimatedBookPageCount
            ?? (localPageCount >= 2 ? localPageCount : null)
        if (total != null) {
            pageCount = total
            page = estimatedBookPageCount != null
                ? Math.max(
                    1,
                    Math.min(pageCount, Math.ceil(safeFraction * pageCount) || 1),
                )
                : Math.max(1, Math.min(pageCount, localPage))
        }
    } else if (estimatedBookPageCount != null) {
        pageCount = estimatedBookPageCount
        page = Math.max(
            1,
            Math.min(pageCount, Math.ceil(safeFraction * pageCount) || 1),
        )
    }
    emit('relocated', {
        cfi,
        fraction: safeFraction,
        sectionIndex,
        chapterLabel: detail.tocItem?.label ?? null,
        page,
        pageCount,
    })
}

function attachViewListeners(targetView) {
    targetView.addEventListener('relocate', handleRelocate)

    targetView.addEventListener('load', event => {
        const doc = event.detail?.doc
        const index = event.detail?.index
        if (!doc || typeof index !== 'number') return
        doc.addEventListener('selectionchange', () => handleSelectionChange(doc, index))
        doc.addEventListener('pointermove', event => forwardPointerEdge(event, doc), { passive: true })
        if (CUSTOM_SELECTION_ENABLED) {
            doc.addEventListener('contextmenu', contextEvent => {
                contextEvent.preventDefault()
            })
            doc.addEventListener('pointerdown', () => {
                if (customSelection?.doc === doc) clearCustomSelection(true)
            })
        } else {
            attachDesktopSelectionHandlers(doc, index)
        }
    })

    targetView.addEventListener('create-overlay', () => {
        for (const annotation of annotations.values()) {
            try {
                Promise.resolve(targetView.addAnnotation({
                    value: annotation.cfiRange,
                    id: annotation.id,
                    color: annotation.color,
                    note: annotation.note,
                })).catch(error => console.error('epub restore annotation failed', error))
            } catch (error) {
                console.error('epub restore annotation failed', error)
            }
        }
    })

    targetView.addEventListener('draw-annotation', event => {
        const { draw, annotation } = event.detail ?? {}
        if (typeof draw !== 'function') return
        const color = isSafeColor(annotation?.color, SEARCH_COLOR)
        draw(Overlayer.highlight, { color })
    })

    targetView.addEventListener('show-annotation', event => {
        const cfiRange = event.detail?.value
        const id = annotationsByRange.get(cfiRange) ?? null
        const annotation = id == null ? null : annotations.get(id) ?? null
        emit('annotationTap', {
            id,
            cfiRange,
            color: annotation?.color ?? null,
            sectionIndex: event.detail?.index ?? null,
        })
    })

    targetView.addEventListener('external-link', event => {
        event.preventDefault()
        emit('blockedNavigation', { url: event.detail?.href_ ?? null })
    })

    targetView.addEventListener('link', event => {
        const href = event.detail?.href
        if (typeof href !== 'string' || !href
            || /^\s*(?:javascript|vbscript|data):/i.test(href)) {
            event.preventDefault()
            emit('blockedNavigation', { url: href ?? null })
        }
    })
}

function tearDownView() {
    if (view) {
        try {
            view.close()
        } catch {
            // The engine may already be gone while the WebView disposes.
        }
        try {
            view.remove()
        } catch {
            // Ignore removal races during teardown.
        }
    }
    view = null
    book = null
    searchGeneration++
    searchResults = []
    activeSearchQuery = null
    annotations = new Map()
    annotationsByRange = new Map()
    stopSelectionAutoScroll()
    stopDesktopSelectionAutoScroll()
    customSelection = null
    desktopSelectionDrag = null
    lastPointerEdgeState = null
    chapterLabelCache = new Map()
    lastStableCfi = null
    estimatedBookPageCount = null
    bookPageEstimateSection = null
    bookPageEstimateLocalCount = null
    clearSelectionState(false)
}

async function openBook(command) {
    const bookUrl = command?.bookUrl
    if (typeof bookUrl !== 'string' || !bookUrl) {
        throw new Error('open requires a bookUrl.')
    }
    const url = new URL(bookUrl, location.origin)
    if (url.origin !== location.origin || !url.pathname.startsWith('/book/')) {
        throw new Error('The EPUB URL must use the loopback server.')
    }

    tearDownView()
    const container = document.getElementById('view-container')
    if (!container) throw new Error('The bridge view container is missing.')

    const requestedPageCount = Number(command?.pageCount)
    if (Number.isInteger(requestedPageCount) && requestedPageCount >= 1) {
        estimatedBookPageCount = requestedPageCount
    }

    const nextBook = await makeBook(url.href)
    installBookSecurity(nextBook)

    const nextView = document.createElement('foliate-view')
    attachViewListeners(nextView)
    container.append(nextView)
    book = nextBook
    view = nextView

    await nextView.open(nextBook)
    applyStyleToRenderer(currentStyle)
    if (view !== nextView) return
    emit('ready', {
        metadata: bookMetadata(nextBook),
        toc: serializeToc(nextBook.toc),
    })
    await nextView.next()
}

async function goTo(target) {
    if (!view) throw new Error('The EPUB book is not open.')
    if (typeof target !== 'string' || !target) {
        throw new Error('goTo requires a CFI or href target.')
    }
    await clearActiveSelection()
    const resolved = view.resolveNavigation(target)
    if (!resolved) throw new Error('The EPUB target could not be resolved.')
    await view.goTo(target)
}

async function applyStyle(command) {
    const style = normalizeStyle(command?.style ?? command)
    currentStyle = style
    if (!view) return
    await clearActiveSelection()
    // Keep the total page count stable when typography or layout changes.
    // Use the collapsed, whitespace-trimmed CFI from the last relocation.
    // The engine's range CFI can begin on the trailing whitespace of the
    // previous page, which lands several pages away when the layout changes.
    const previousCfi = lastStableCfi ?? view.lastLocation?.cfi
    applyStyleToRenderer(style)
    if (previousCfi) {
        try {
            await view.goTo(previousCfi)
        } catch (error) {
            console.error('epub restore position after style failed', error)
        }
    }
}

function resolveSearchPageEstimate() {
    if (Number.isInteger(estimatedBookPageCount)
        && estimatedBookPageCount >= 1) {
        return estimatedBookPageCount
    }
    try {
        const fractions = view?.getSectionFractions?.() ?? []
        const sectionIndex = view?.lastLocation?.section?.current
        if (!Number.isInteger(sectionIndex) || sectionIndex < 0) return null
        const start = fractions[sectionIndex] ?? 0
        const end = fractions[sectionIndex + 1] ?? 0
        const weight = end - start
        const localPageCount = Math.max(
            0,
            Math.round((view?.renderer?.pages ?? 0) - 2),
        )
        if (weight <= 0 || localPageCount < 2) return null
        const candidate = Math.round(localPageCount / weight)
        if (Number.isFinite(candidate) && candidate >= localPageCount) {
            estimatedBookPageCount = candidate
            bookPageEstimateSection = sectionIndex
            bookPageEstimateLocalCount = localPageCount
            return candidate
        }
    } catch {
        // Keep page numbers null when a layout estimate is unavailable.
    }
    return null
}

function searchPageForLocation(sectionIndex, sectionFraction) {
    if (!Number.isInteger(sectionIndex) || !Number.isFinite(sectionFraction)) {
        return null
    }
    const totalPages = resolveSearchPageEstimate()
    if (!Number.isInteger(totalPages) || totalPages < 1) return null
    try {
        const fractions = view?.getSectionFractions?.() ?? []
        const start = fractions[sectionIndex] ?? 0
        const end = fractions[sectionIndex + 1] ?? start
        const globalFraction = start
            + (end - start) * Math.max(0, Math.min(1, sectionFraction))
        return Math.max(
            1,
            Math.min(totalPages, Math.ceil(globalFraction * totalPages) || 1),
        )
    } catch {
        return null
    }
}

function searchResultItem(item, fallbackSectionIndex = null) {
    const sectionIndex = Number.isInteger(item?.sectionIndex)
        ? item.sectionIndex
        : fallbackSectionIndex
    const chapterLabel = typeof item?.chapterLabel === 'string'
        && item.chapterLabel.trim()
        ? item.chapterLabel.trim()
        : null
    const sectionFraction = Number(item?.sectionFraction)
    const page = searchPageForLocation(sectionIndex, sectionFraction)
    return {
        cfi: item.cfi,
        excerpt: typeof item?.excerpt === 'string' ? item.excerpt : '',
        sectionIndex,
        chapterLabel,
        page,
    }
}

async function runSearch(command) {
    if (!view) throw new Error('The EPUB book is not open.')
    const query = command?.query
    if (typeof query !== 'string' || !query.trim()) {
        throw new Error('search requires a non-empty query.')
    }

    const generation = ++searchGeneration
    activeSearchQuery = query
    searchResults = []
    view.clearSearch()
    emit('searchStarted', { query })

    const iterator = view.search({
        query,
        draw: Overlayer.highlight,
        drawOptions: { color: SEARCH_COLOR },
    })

    let sectionCursor = -1
    let textlessSections = 0

    for await (const result of iterator) {
        if (generation !== searchGeneration) return
        if (result === 'done') break
        if (!result) continue

        if (Array.isArray(result.subitems)) {
            const batch = result.subitems
                .filter(item => typeof item?.cfi === 'string')
                .map(item => searchResultItem(item, result.index ?? null))
            if (batch.length) {
                searchResults.push(...batch)
                emit('searchResults', {
                    query,
                    results: batch,
                    total: searchResults.length,
                })
            }
            continue
        }

        if (typeof result.cfi === 'string') {
            const item = searchResultItem(result, result.index ?? null)
            searchResults.push(item)
            emit('searchResults', {
                query,
                results: [item],
                total: searchResults.length,
            })
            continue
        }

        if (typeof result.progress === 'number') {
            sectionCursor++
            let hasText = true
            try {
                const section = view.book?.sections?.[sectionCursor]
                if (section?.createDocument) {
                    const doc = await section.createDocument()
                    hasText = Boolean(doc?.body?.textContent?.trim())
                }
            } catch {
                hasText = false
            }
            if (generation !== searchGeneration) return
            if (!hasText) textlessSections++
            emit('searchProgress', {
                query,
                progress: Math.max(0, Math.min(1, result.progress)),
                sectionIndex: sectionCursor,
                hasText,
            })
        }
    }

    if (generation !== searchGeneration) return
    emit('searchComplete', {
        query,
        total: searchResults.length,
        textlessSections,
    })
}

async function setAnnotations(command) {
    const rawList = command?.annotations
    if (!Array.isArray(rawList)) {
        throw new Error('setAnnotations requires an annotations list.')
    }
    const previous = [...annotations.values()]
    annotations = new Map()
    annotationsByRange = new Map()
    for (const annotation of previous) {
        if (!view) continue
        try {
            await view.deleteAnnotation({ value: annotation.cfiRange })
        } catch (error) {
            console.error('epub remove annotation failed', error)
        }
    }
    const next = []
    for (const raw of rawList) {
        const annotation = normalizeAnnotation(raw)
        if (!annotation) continue
        if (annotations.has(annotation.id)) continue
        annotations.set(annotation.id, annotation)
        annotationsByRange.set(annotation.cfiRange, annotation.id)
        next.push(annotation)
    }
    if (!view) return
    for (const annotation of next) {
        try {
            await view.addAnnotation({
                value: annotation.cfiRange,
                id: annotation.id,
                color: annotation.color,
                note: annotation.note,
            })
        } catch (error) {
            console.error('epub add annotation failed', error)
        }
    }
}

async function addDebugHighlight(command) {
    if (!view) throw new Error('The EPUB book is not open.')
    const id = command?.id
    const cfiRange = command?.cfiRange
    const color = resolveHighlightColor(command?.color, SEARCH_COLOR)
    if (typeof id !== 'string' || !id) throw new Error('addDebugHighlight requires an id.')
    if (typeof cfiRange !== 'string' || !cfiRange.startsWith('epubcfi(')) {
        throw new Error('addDebugHighlight requires a CFI range.')
    }
    const existing = annotations.get(id)
    if (existing) {
        annotationsByRange.delete(existing.cfiRange)
        Promise.resolve(view.deleteAnnotation({ value: existing.cfiRange }))
            .catch(error => console.error('epub remove highlight failed', error))
    }
    const annotation = { id, cfiRange, color, note: command?.note ?? null }
    annotations.set(id, annotation)
    annotationsByRange.set(cfiRange, id)
    Promise.resolve(view.addAnnotation({
        value: cfiRange,
        id,
        color,
        note: annotation.note,
    })).catch(error => console.error('epub add highlight failed', error))
}

function removeDebugHighlight(command) {
    const id = command?.id
    if (typeof id !== 'string' || !id) throw new Error('removeDebugHighlight requires an id.')
    const annotation = annotations.get(id)
    if (!annotation) return
    annotations.delete(id)
    if (annotationsByRange.get(annotation.cfiRange) === id) {
        annotationsByRange.delete(annotation.cfiRange)
    }
    if (view) {
        Promise.resolve(view.deleteAnnotation({ value: annotation.cfiRange }))
            .catch(error => console.error('epub remove highlight failed', error))
    }
}

async function resolveChapterLabels(command) {
    const requestId = Number.isInteger(command?.requestId)
        ? command.requestId
        : null
    const rawTargets = Array.isArray(command?.targets) ? command.targets : []
    const targets = rawTargets.filter(
        target => typeof target === 'string' && target.length > 0,
    )
    const labels = {}
    if (!view?.book) {
        emit('chapterLabels', { requestId, labels })
        return
    }
    const docs = new Map()
    try {
        for (const content of view.renderer?.getContents?.() ?? []) {
            if (Number.isInteger(content?.index) && content.doc) {
                docs.set(content.index, content.doc)
            }
        }
    } catch {
        // Fall back to loading section documents as needed.
    }
    for (const target of targets) {
        if (chapterLabelCache.has(target)) {
            const cached = chapterLabelCache.get(target)
            if (cached) labels[target] = cached
            continue
        }
        let label = null
        try {
            const resolved = view.resolveNavigation(target)
            const index = resolved?.index
            const section = Number.isInteger(index)
                ? view.book.sections?.[index]
                : null
            if (section) {
                let doc = docs.get(index) ?? null
                if (!doc && typeof section.createDocument === 'function') {
                    doc = await section.createDocument()
                    if (doc) docs.set(index, doc)
                }
                if (doc) {
                    const anchor = resolved.anchor
                    let range = typeof anchor === 'function'
                        ? anchor(doc)
                        : anchor
                    if (range && typeof range.cloneRange !== 'function'
                        && range.nodeType) {
                        const element = range
                        range = doc.createRange()
                        if (element.nodeType === 1) {
                            range.selectNodeContents(element)
                        } else {
                            range.selectNode(element)
                        }
                    }
                    if (range && typeof range.cloneRange === 'function') {
                        const tocItem = view.getProgressOf?.(index, range)?.tocItem
                        const rawLabel = tocItem?.label
                        if (typeof rawLabel === 'string' && rawLabel.trim()) {
                            label = rawLabel.trim()
                        }
                    }
                }
            }
        } catch (error) {
            console.warn('chapter label resolution failed', error)
        }
        chapterLabelCache.set(target, label)
        if (label) labels[target] = label
    }
    emit('chapterLabels', { requestId, labels })
}

const NAVIGATION_TIMEOUT_MS = 8000

function withTimeout(promise, label, timeoutMs = NAVIGATION_TIMEOUT_MS) {
    let timer = null
    const timeout = new Promise((_, reject) => {
        timer = setTimeout(() => {
            const error = new Error(`${label} timed out.`)
            error.code = 'WISE_TIMEOUT'
            reject(error)
        }, timeoutMs)
    })
    return Promise.race([Promise.resolve(promise), timeout]).finally(() => {
        if (timer != null) clearTimeout(timer)
    })
}

async function runNavigation(label, action) {
    try {
        await withTimeout(action(), label)
    } catch (error) {
        if (error?.code === 'WISE_TIMEOUT') {
            try {
                view?.resetNavigation?.()
            } catch {
                // The view may already be torn down.
            }
        }
        throw error
    }
}

async function handleCommand(rawCommand) {
    const command = rawCommand && typeof rawCommand === 'object'
        ? rawCommand
        : null
    if (!command) throw new Error('The bridge command must be an object.')
    const type = command.type
    switch (type) {
        case 'ping':
            emit('pageReady', { protocol: 1 })
            return
        case 'open':
            await openBook(command)
            return
        case 'getToc':
            emit('toc', { toc: serializeToc(book?.toc) })
            return
        case 'goTo':
            await runNavigation('goTo', () =>
                goTo(command.target ?? command.cfi ?? command.href))
            return
        case 'goToSearchResult':
            await runNavigation('goToSearchResult', () =>
                goTo(command.cfi ?? command.target))
            return
        case 'next':
            if (!view) throw new Error('The EPUB book is not open.')
            await clearActiveSelection()
            await runNavigation('next', () => view.next())
            return
        case 'previous':
            if (!view) throw new Error('The EPUB book is not open.')
            await clearActiveSelection()
            await runNavigation('previous', () => view.prev())
            return
        case 'goToFraction': {
            if (!view) throw new Error('The EPUB book is not open.')
            const fraction = Number(command.fraction)
            if (!Number.isFinite(fraction)) {
                throw new Error('goToFraction requires a finite fraction.')
            }
            await clearActiveSelection()
            await runNavigation('goToFraction', () =>
                view.goToFraction(Math.max(0, Math.min(1, fraction))))
            return
        }
        case 'adjustSelection':
            await adjustCustomSelection(
                command.handle,
                Number(command.x),
                Number(command.y),
                command.allowPageTurn !== false,
            )
            return
        case 'deselect':
            if (customSelection) clearCustomSelection(false)
            if (view) view.deselect()
            clearSelectionState(true)
            await leaveSelectionScrollFlow()
            return
        case 'resolveChapterLabels':
            await resolveChapterLabels(command)
            return
        case 'addDebugHighlight':
            addDebugHighlight(command)
            return
        case 'removeDebugHighlight':
            removeDebugHighlight(command)
            return
        case 'setAnnotations':
            await setAnnotations(command)
            return
        case 'search':
            void runSearch(command).catch(error => fail('search', error))
            return
        case 'clearSearch':
            searchGeneration++
            activeSearchQuery = null
            searchResults = []
            if (view) view.clearSearch()
            emit('searchCleared')
            return
        case 'style':
        case 'setStyle':
            await applyStyle(command)
            return
        case 'close':
            tearDownView()
            emit('closed', { reason: 'command' })
            return
        default:
            throw new Error(`Unknown bridge command: ${String(type)}`)
    }
}

let commandQueue = Promise.resolve()

function receive(payload) {
    let command
    try {
        command = typeof payload === 'string' ? JSON.parse(payload) : payload
    } catch (error) {
        fail(null, error)
        return
    }
    commandQueue = commandQueue.then(async () => {
        try {
            await handleCommand(command)
        } catch (error) {
            fail(command?.type ?? null, error)
        }
    })
}

window.wiseEpubBridge = { receive }

document.addEventListener('pointermove', event => forwardPointerEdge(event), { passive: true })
window.addEventListener('pointerup', () => {
    stopDesktopSelectionAutoScroll()
    desktopSelectionDrag = null
})

let selectionResizeTimer = null
window.addEventListener('resize', () => {
    if (!customSelection) return
    if (selectionResizeTimer != null) clearTimeout(selectionResizeTimer)
    selectionResizeTimer = setTimeout(() => {
        selectionResizeTimer = null
        if (customSelection) emitCustomSelection(true)
    }, 60)
})

window.addEventListener('beforeunload', () => {
    tearDownView()
    emit('closed', { reason: 'unload' })
})

emit('pageReady', { protocol: 1 })
