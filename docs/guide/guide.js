const menu = document.querySelector('details')
const narrow = matchMedia('(max-width: 840px)')
const language = document.querySelector('.language')
const links = [...menu.querySelectorAll('a[href^="#"]')]
const sections = links.map(link => document.querySelector(link.hash))

function sizeMenu() {
  menu.open = !narrow.matches
}
sizeMenu()
narrow.addEventListener('change', sizeMenu)
menu.addEventListener('click', event => {
  if (narrow.matches && event.target.closest('a')) menu.open = false
})

function highlight() {
  const top = parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop) + 8
  const index = sections.findLastIndex(section => section.getBoundingClientRect().top <= top)
  // Short chapters near the end cannot scroll all the way up to the header.
  const atEnd = window.scrollY + innerHeight >= document.documentElement.scrollHeight - 2
  let current = links[index]
  if (atEnd) {
    current = links.find((link, i) => i >= index && link.hash === location.hash) || links.at(-1)
  }
  const previous = menu.querySelector('[aria-current]')
  if (previous !== current) {
    previous?.removeAttribute('aria-current')
    current?.setAttribute('aria-current', 'location')
  }
  language.hash = current?.hash || ''
  if (current?.hash === '#installation' && location.hash === '#first-launch') {
    language.hash = '#first-launch'
  }
}
addEventListener('scroll', highlight, { passive: true })
addEventListener('resize', highlight)
addEventListener('hashchange', highlight)
highlight()

const ru = document.documentElement.lang === 'ru'
for (const code of document.querySelectorAll('pre > code.language-sh')) {
  const pre = code.parentNode
  const wrapper = document.createElement('div')
  wrapper.className = 'command'
  const button = document.createElement('button')
  const label = ru ? 'Скопировать' : 'Copy'
  button.textContent = label
  button.setAttribute('aria-live', 'polite')
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(code.textContent.trimEnd())
      button.textContent = ru ? 'Скопировано' : 'Copied'
    } catch {
      const range = document.createRange()
      range.selectNodeContents(code)
      const selection = getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      button.textContent = ru ? 'Нажми ⌘C' : 'Press ⌘C'
    }
    setTimeout(() => { button.textContent = label }, 2000)
  })
  pre.before(wrapper)
  wrapper.append(button, pre)
}
