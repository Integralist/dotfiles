const assert = require('node:assert/strict')
const path = require('node:path')
const { pathToFileURL } = require('node:url')

const modulePath = path.join(__dirname, '../.config/herdr-app/mods/aicosts/ansi.js')

;(async () => {
	const { parseAnsiLine, xterm256, afterMarker } = await import(pathToFileURL(modulePath).href)

	// aicosts colours: header 81, daily subtotal 220, grand total 83.
	assert.equal(xterm256(81), '#5fd7ff')
	assert.equal(xterm256(220), '#ffd700')
	assert.equal(xterm256(83), '#5fff5f')
	assert.equal(xterm256(232), '#080808')
	assert.equal(xterm256(5), null, 'palette entries below 16 are not mapped')
	assert.equal(xterm256(undefined), null)

	assert.deepEqual(parseAnsiLine(''), [])
	assert.deepEqual(parseAnsiLine('plain  text'), [{ text: 'plain  text', color: null, bold: false }])

	assert.deepEqual(parseAnsiLine('\x1b[1m\x1b[38;5;81mDate  Model\x1b[0m'), [
		{ text: 'Date  Model', color: '#5fd7ff', bold: true },
	])
	assert.deepEqual(parseAnsiLine('\x1b[1m\x1b[38;5;220m$1.36 (daily subtotal)\x1b[0m'), [
		{ text: '$1.36 (daily subtotal)', color: '#ffd700', bold: true },
	])

	assert.deepEqual(parseAnsiLine('a\x1b[1mb\x1b[0mc'), [
		{ text: 'a', color: null, bold: false },
		{ text: 'b', color: null, bold: true },
		{ text: 'c', color: null, bold: false },
	])
	assert.deepEqual(parseAnsiLine('\x1b[1;38;5;83mx\x1b[m y'), [
		{ text: 'x', color: '#5fff5f', bold: true },
		{ text: ' y', color: null, bold: false },
	])

	// Unknown escapes are dropped, never shown.
	const unknown = parseAnsiLine('\x1b[2Kfoo\x1b[31mbar\x1b[?25l')
	assert.equal(unknown.map((run) => run.text).join(''), 'foobar')
	assert.ok(unknown.every((run) => run.color === null && !run.bold))

	// Shell start-up noise before the marker is dropped.
	assert.equal(afterMarker('ssh-agent running.\n.zshrc loaded\n@@M@@\nrow 1\nrow 2', '@@M@@'), 'row 1\nrow 2')
	assert.equal(afterMarker('no marker here', '@@M@@'), 'no marker here', 'without a marker keep everything')

	console.log('PASS  aicosts ANSI parser')
})().catch((error) => {
	console.error(error)
	process.exit(1)
})
