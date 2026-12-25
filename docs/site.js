const waves = document.querySelector('.waves g')
for (let i = 0; i < 38; i++) {
  const line = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  line.setAttribute('d', `M -20 ${110+i*10} C 245 ${20+i*17} 290 ${880-i*12} 740 ${605-i*10}`)
  waves.append(line)
}

const controls = document.querySelector('.switch')
const shots = document.querySelectorAll(`.screens a[lang="${document.documentElement.lang}"]`)
const buttons = controls.querySelectorAll('button')
buttons.forEach((button, index) => {
  button.addEventListener('click', () => {
    buttons.forEach((item, i) => {
      item.setAttribute('aria-pressed', String(i === index))
      shots[i].hidden = i !== index
    })
  })
})
controls.hidden = false

const ru = document.documentElement.lang === 'ru'
const copy = document.querySelector('#copy')
const statusText = document.querySelector('[role="status"]')
const command = document.querySelector('code')
copy.title = ru ? 'Скопировать команду Homebrew' : 'Copy Homebrew command'
copy.setAttribute('aria-label', copy.title)
copy.hidden = false
let timeout
copy.addEventListener('click', async () => {
  try {
    await navigator.clipboard.writeText(command.textContent)
    statusText.textContent = ru ? 'Скопировано' : 'Copied'
  } catch {
    window.getSelection().selectAllChildren(command)
    statusText.textContent = ru ? 'Нажми ⌘C' : 'Press ⌘C'
  }
  clearTimeout(timeout)
  timeout = setTimeout(() => { statusText.textContent = '' }, 2400)
})
