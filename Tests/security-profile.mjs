// macOS integration harness. Node 22+, no dependencies. Only use a fresh
// test profile, including when the regular browser is open.
import assert from 'node:assert/strict'
import {spawn, spawnSync} from 'node:child_process'
import {once} from 'node:events'
import fs from 'node:fs'
import {createServer} from 'node:http'
import {tmpdir} from 'node:os'
import {join, resolve} from 'node:path'
import {setTimeout as wait} from 'node:timers/promises'

export async function until(check, timeout = 12000) {
    const deadline = Date.now() + timeout
    do {
        const result = await check()
        if (result) return result
        await wait(150)
    } while (Date.now() < deadline)
    throw Error('Timed out waiting for ' + check.name)
}

async function connect(url, sockets) {
    const socket = new WebSocket(url)
    sockets.push(socket)
    await once(socket, 'open', {signal: AbortSignal.timeout(5000)})
    let id = 0
    const pending = new Map()
    socket.onmessage = event => {
        const message = JSON.parse(event.data)
        pending.get(message.id)?.(message)
        pending.delete(message.id)
    }
    return (method, params = {}) => new Promise((ok, fail) => {
        const timeout = setTimeout(() => fail(Error(method + ' timed out')), 10000)
        pending.set(++id, reply => {
            clearTimeout(timeout)
            if (reply.error) fail(Error(reply.error.message))
            else ok(reply.result)
        })
        socket.send(JSON.stringify({id, method, params}))
    })
}

export async function profile(test, app = 'OpenBrowser') {
    // The parent owns the clone and removes its Keychain item even on failure.
    if (!process.env.OPENBROWSER_ISOLATED_APP) {
        const child = spawnSync('python3', ['Tests/isolated-app.py', resolve('build', app + '.app'),
            process.execPath, ...process.argv.slice(1)], {stdio: 'inherit'})
        if (child.error) throw child.error
        assert.equal(child.status, 0, 'Isolated browser test failed')
        return
    }
    const root = fs.mkdtempSync(join(tmpdir(), 'openbrowser-security-'))
    const data = join(root, 'data')
    const chromium = join(data, 'Chromium')
    fs.mkdirSync(data)
    fs.writeFileSync(join(data, 'settings.json'), JSON.stringify({
        hasSeenImportPrompt: true, warnBeforeQuitting: false, toolbarDefaultMigrated: true
    }))
    const server = createServer((req, res) => {
        res.setHeader('Content-Type', 'text/html')
        res.end(req.url === '/frame' ? 'child' : '<title>OpenBrowser local test</title><iframe src="http://localhost:' +
            server.address().port + '/frame"></iframe>')
    })
    server.listen(0, '127.0.0.1')
    await once(server, 'listening')
    const url = 'http://127.0.0.1:' + server.address().port + '/'
    let binary = join(process.env.OPENBROWSER_ISOLATED_APP, 'Contents/MacOS', app)
    async function run(check, {netLog = false, reject = false, startupTimeout = 60000} = {}) {
        const commands = join(root, 'commands')
        const portFile = join(chromium, 'DevToolsActivePort')
        for (const file of [commands, portFile]) fs.rmSync(file, {force: true})
        const args = ['--remote-debugging-port=0']
        if (netLog) args.push('--log-net-log=' + join(root, 'net.json'))
        const child = spawn(binary, args, {stdio: ['ignore', 'ignore', 'pipe'], env: {
            ...process.env, OPENBROWSER_DATA_DIR: data, OPENBROWSER_COMMAND_FILE: commands,
            OPENBROWSER_TEST_BACKGROUND: '1'
        }})
        let output = ''
        child.stderr.on('data', b => { output = (output + b).slice(-20000) })
        const exited = once(child, 'exit')
        const command = text => fs.appendFileSync(commands, 'openbrowser://' + text + '\n')
        const sockets = []
        let completed = false
        try {
            if (reject) {
                await until(function refused() { return child.exitCode !== null || fs.existsSync(commands) }, 60000)
                assert.equal(child.exitCode, 1)
                assert.match(output, /different Keychain item/)
                return
            }
            await until(function startupAndKeychainAccess() {
                assert.equal(child.exitCode, null, 'Startup failed. Check access to the OpenBrowser Keychain item.')
                return fs.existsSync(commands) && fs.existsSync(portFile)
            }, startupTimeout)
            const [port, endpoint] = fs.readFileSync(portFile, 'utf8').trim().split('\n')
            const origin = 'ws://127.0.0.1:' + port
            const browser = await connect(origin + endpoint, sockets)
            const targets = async () => (await browser('Target.getTargets')).targetInfos
            command('open?url=' + encodeURIComponent(url))
            const page = await until(async function localPage() {
                return (await targets()).find(t => t.type === 'page' && t.url === url)
            })
            const tab = await connect(origin + '/devtools/page/' + page.targetId, sockets)
            const evaluate = async expression => {
                const reply = await tab('Runtime.evaluate', {expression, awaitPromise: true, returnByValue: true})
                assert(!reply.exceptionDetails, 'Test page evaluation failed')
                return reply.result.value
            }
            await check({browser, tab, targets, evaluate, page})
            completed = true
        } finally {
            sockets.forEach(s => s.close())
            if (fs.existsSync(commands) && child.exitCode === null) command('debug?quit=1')
            const timer = setTimeout(() => child.kill('SIGKILL'), 15000)
            const [status] = await exited
            clearTimeout(timer)
            // Preserve a startup or test error if cleanup had to stop a hung browser.
            if (completed) assert.equal(status, 0, 'Test browser did not quit normally')
        }
    }
    try {
        const useRebuiltDevApp = () => {
            assert.equal(app, 'OpenBrowserDev')
            const result = spawnSync('python3', ['Tests/isolated-app.py', '--rebuilt'], {stdio: 'inherit'})
            assert.equal(result.status, 0, 'Rebuilt test copy failed')
            binary = resolve(process.env.OPENBROWSER_ISOLATED_APP, '..', 'rebuilt', app + '.app', 'Contents/MacOS', app)
        }
        await test({run, root, chromium, url, binary, useRebuiltDevApp})
    } finally {
        server.close()
        fs.rmSync(root, {force: true, recursive: true})
    }
}
