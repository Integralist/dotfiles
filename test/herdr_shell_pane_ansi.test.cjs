const assert = require('node:assert/strict')
const path = require('node:path')
const { pathToFileURL } = require('node:url')

const modDir = path.join(__dirname, '../.config/herdr-app/mods/shell-pane')
const load = (name) => import(pathToFileURL(path.join(modDir, name)).href)

;(async () => {
	const { parseAnsiLine, xterm256, afterMarker } = await load('ansi.js')
	const { paneConfig, shellCommand } = await load('config.js')

	const plain = { color: null, bold: false, dim: false }

	// Colours the aicosts and au commands use: 81, 220, 83, 208, 141, 75.
	assert.equal(xterm256(81), '#5fd7ff')
	assert.equal(xterm256(220), '#ffd700')
	assert.equal(xterm256(83), '#5fff5f')
	assert.equal(xterm256(208), '#ff8700')
	assert.equal(xterm256(141), '#af87ff')
	assert.equal(xterm256(75), '#5fafff')
	assert.equal(xterm256(232), '#080808')
	assert.equal(xterm256(5), null, 'palette entries below 16 are not mapped')
	assert.equal(xterm256(undefined), null)

	assert.deepEqual(parseAnsiLine(''), [])
	assert.deepEqual(parseAnsiLine('plain  text'), [{ text: 'plain  text', ...plain }])

	assert.deepEqual(parseAnsiLine('\x1b[1m\x1b[38;5;81mDate  Model\x1b[0m'), [
		{ text: 'Date  Model', color: '#5fd7ff', bold: true, dim: false },
	])
	assert.deepEqual(parseAnsiLine('\x1b[1m\x1b[38;5;220m$1.36 (daily subtotal)\x1b[0m'), [
		{ text: '$1.36 (daily subtotal)', color: '#ffd700', bold: true, dim: false },
	])

	assert.deepEqual(parseAnsiLine('a\x1b[1mb\x1b[0mc'), [
		{ text: 'a', ...plain },
		{ text: 'b', color: null, bold: true, dim: false },
		{ text: 'c', ...plain },
	])
	assert.deepEqual(parseAnsiLine('\x1b[1;38;5;83mx\x1b[m y'), [
		{ text: 'x', color: '#5fff5f', bold: true, dim: false },
		{ text: ' y', ...plain },
	])

	// Dim (SGR 2) is what au uses for detail lines; 22 clears bold and dim.
	assert.deepEqual(parseAnsiLine('\x1b[2mCopilot CLI:\x1b[0m $0.15'), [
		{ text: 'Copilot CLI:', color: null, bold: false, dim: true },
		{ text: ' $0.15', ...plain },
	])
	assert.deepEqual(parseAnsiLine('\x1b[1;2mx\x1b[22my'), [
		{ text: 'x', color: null, bold: true, dim: true },
		{ text: 'y', ...plain },
	])

	// Unknown escapes are dropped, never shown.
	const unknown = parseAnsiLine('\x1b[2Kfoo\x1b[31mbar\x1b[?25l')
	assert.equal(unknown.map((run) => run.text).join(''), 'foobar')
	assert.ok(unknown.every((run) => run.color === null && !run.bold && !run.dim))

	// Shell start-up noise before the marker is dropped.
	assert.equal(afterMarker('ssh-agent running.\n.zshrc loaded\n@@M@@\nrow 1\nrow 2', '@@M@@'), 'row 1\nrow 2')
	assert.equal(afterMarker('no marker here', '@@M@@'), 'no marker here', 'without a marker keep everything')

	// Layout props: cmd is required, minutes defaults to 5 and must be at least 1.
	assert.deepEqual(paneConfig({ cmd: 'aicosts 1' }), { cmd: 'aicosts 1', ms: 5 * 60 * 1000 })
	assert.deepEqual(paneConfig({ cmd: '  au  ', minutes: 10 }), { cmd: 'au', ms: 10 * 60 * 1000 })
	assert.equal(paneConfig({ cmd: 'au', minutes: 0 }).ms, 5 * 60 * 1000, 'minutes below 1 fall back to the default')
	assert.equal(paneConfig({ cmd: 'au', minutes: 'soon' }).ms, 5 * 60 * 1000, 'non-numeric minutes fall back to the default')
	for (const bad of [undefined, null, {}, { cmd: '' }, { cmd: '   ' }, { cmd: 7 }]) {
		const config = paneConfig(bad)
		assert.match(config.error, /cmd/, `missing cmd should explain itself: ${JSON.stringify(bad)}`)
		assert.equal(config.cmd, undefined)
	}

	// The command prints a marker first, then runs with colour forced on.
	assert.equal(shellCommand('au', '@@M@@'), 'print -r -- @@M@@; CLICOLOR_FORCE=1 au')

	const layout = require('../.config/herdr-app/layouts/main-aicosts.json')
	const keys = require('../.config/herdr-app/keys.json')
	const find = (node, id) => node.id === id ? node : node.children?.map((child) => find(child, id)).find(Boolean)
	const strip = find(layout, 'aicosts')
	assert.notEqual(strip.hidden, true, 'the cost strip is visible by default')
	assert.equal(strip.size.px, 32)
	assert.equal(strip.min, strip.size.px)
	assert.equal(strip.max, strip.size.px)
	assert.deepEqual(strip.children.map(({ content }) => content.props.cmd), ['aicosts --compact', 'au --compact'])
	assert.ok(strip.children.every(({ content }) => content.props.singleLine === true))
	assert.equal(keys['layout:main-aicosts']?.['cmd-j'], undefined)

	console.log('PASS  shell-pane ANSI parser and config')
})().catch((error) => {
	console.error(error)
	process.exit(1)
})
