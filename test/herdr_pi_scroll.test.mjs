import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { scroll } from '../.config/herdr-app/mods/pi-scroll/scroll.js'

const config = path => JSON.parse(readFileSync(new URL('../.config/herdr-app/' + path, import.meta.url)))
const focus = { terminal: 't2' }
const pi = { terminal: 't2', app: 'pi', scroll: null }

function commands(direction, pane, target = focus) {
	const calls = []
	scroll(direction, target, [{ ...pi, terminal: 't1' }, pane], (...args) => calls.push(args))
	return calls
}

for (const [direction, pages] of [['up', -0.5], ['down', 0.5]]) {
	test(direction + ': only fullscreen Pi receives a key', () => {
		assert.deepEqual(commands(direction, pi), [
			['terminal.send_key', { terminal: 't2', keys: 'cmd-' + direction }]
		])
		for (const pane of [
			{ ...pi, scroll: { from_bottom: 0 } },
			{ ...pi, app: null, scroll: { from_bottom: 20 } },
			{ ...pi, app: 'nvim' },
			{ terminal: 't2', app: 'pi' },
			{ ...pi, terminal: 'other' }
		]) {
			assert.deepEqual(commands(direction, pane), [
				['terminal.scroll', { terminal: 't2', pages }]
			])
		}
	})

	test(direction + ': shortcut is scoped to the layout with a listener', () => {
		const keys = config('keys.json')
		assert.equal(keys.terminal['cmd-' + direction], undefined)
		assert.equal(keys['layout:main-aicosts']['cmd-' + direction], 'pi-scroll.' + direction)
		assert.deepEqual(keys.global['cmd-' + direction], { command: 'terminal.scroll', args: { pages } })
		const hasListener = node => !node.hidden && (node.content?.mod === 'pi-scroll' || node.children?.some(hasListener))
		assert.ok(hasListener(config('layouts/main-aicosts.json')))
	})
}

test('ignore unrelated commands and missing terminal focus', () => {
	assert.deepEqual(commands('focus', pi), [])
	assert.deepEqual(commands('down', pi, null), [])
	assert.deepEqual(commands('up', pi, { terminal: null }), [])
})
