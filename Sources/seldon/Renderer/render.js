const main = document.querySelector('main')
let previousHeight = -1
function layout() {
  const measures = Array.from(main.querySelectorAll('.math'), el => {
    const math = el.querySelector('.katex')
    return [el, math && math.getBoundingClientRect().width > el.parentElement.clientWidth + 0.5]
  })
  for (const [el, wide] of measures) el.classList.toggle('wide', !!wide)
  const height = Math.ceil(main.getBoundingClientRect().height)
  if (previousHeight !== height) {
    window.webkit.messageHandlers.height.postMessage(height)
    previousHeight = height
  }
}
new ResizeObserver(layout).observe(main)
document.fonts.addEventListener('loadingdone',layout)
function render(source, size, dark, zh, streaming = false) {
  document.documentElement.style.colorScheme = dark ? 'dark' : 'light'
  document.body.style.fontSize = size + 'px'
  document.documentElement.lang = zh ? 'zh-Hans' : 'en'
  const formulas = []
  const prefix = 'AX' + crypto.randomUUID().replaceAll('-', '') + 'M'
  // Protect TeX from Markdown emphasis and backslash processing. Skip code.
  const token = (tex, display, partial = false) => {
    formulas.push([tex,display,partial])
    return prefix + (formulas.length-1) + 'Z'
  }
  const md = source.replace(/(\x60{3}[\s\S]*?(?:\x60{3}|$)|~~~[\s\S]*?(?:~~~|$)|\x60[^\n\x60]*\x60)|\$\$([\s\S]*?)\$\$|\\\[([\s\S]*?)\\\]|\\\((.*?)\\\)|(?<!\\)\$([^\n$]+?)\$|(\$\$|\\\[|\\\(|(?<!\\)\$(?![\d\s]))([\s\S]*)$/g,
    (match, code, block, bracket, inline, dollar, open, tail) => {
      if (code) return code
      if (open) return streaming ? token(tail,open === '$$' || open === '\\[',true) : match
      return token(block ?? bracket ?? inline ?? dollar,block !== undefined || bracket !== undefined)
    })
  const next = document.createElement('div')
  next.innerHTML = DOMPurify.sanitize(marked.parse(md, {gfm:true}), {
    ALLOWED_TAGS:'p a strong em del hr br h1 h2 h3 h4 h5 h6 pre code ol li ul table thead tbody th tr td blockquote'.split(' '),
    ALLOWED_ATTR:['class','href','start'], ALLOW_DATA_ATTR:false
  })
  // Compare sanitized blocks before typesetting. Ignore the random token prefix,
  // but include each formula's source so a changed expression invalidates its block.
  const marker = new RegExp(prefix+'(\\d+)Z','g')
  const retained = new Set()
  Array.from(next.childNodes).forEach((child, index) => {
    const markup = child.outerHTML ?? child.textContent
    const key = JSON.stringify([zh, markup.split(marker).map((part,i) =>
      i % 2 ? formulas[Number(part)] : part)])
    if (main.childNodes[index]?.renderKey === key) {
      const placeholder = document.createComment('')
      retained.add(placeholder)
      child.replaceWith(placeholder)
    } else {
      child.renderKey = key
    }
  })
  const walker = document.createTreeWalker(next,NodeFilter.SHOW_TEXT)
  const nodes = []
  while (walker.nextNode()) if (walker.currentNode.data.includes(prefix)) nodes.push(walker.currentNode)
  for (const node of nodes) {
    const parts = node.data.split(new RegExp(prefix+'(\\d+)Z','g'))
    node.replaceWith(...parts.map((part,i) => {
      if (i%2===0) return part
      const [tex,displayMode,partial] = formulas[Number(part)]
      const el = document.createElement('span')
      el.className = displayMode ? 'math display' : 'math'
      try {
        if (partial && !tex.trim()) el.textContent = '…'
        else katex.render(tex,el,{displayMode,throwOnError:partial,trust:false,maxSize:50})
      } catch {
        el.textContent = '…'
      }
      return el
    }))
  }
  for (const code of next.querySelectorAll('pre code')) {
    const original = code.textContent
    hljs.highlightElement(code)
    const button = document.createElement('button')
    button.textContent = zh ? '复制代码' : 'Copy code'
    button.onclick = () => window.webkit.messageHandlers.copy.postMessage(original)
    code.before(button)
  }
  // Keep completed paragraphs, selection and horizontal scroll positions intact.
  let old = main.firstChild
  for (const child of Array.from(next.childNodes)) {
    if (!old) { main.append(child); continue }
    const following = old.nextSibling
    if (!retained.has(child)) main.replaceChild(child,old)
    old = following
  }
  while (old) {
    const following = old.nextSibling
    old.remove()
    old = following
  }
  layout()
}
