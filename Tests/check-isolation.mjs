// Run from the repository root after scripts/build.sh debug.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {profile, until} from './security-profile.mjs'

await profile(async ({run}) => {
    await run(async ({browser, targets, page}) => {
        // Same machine, different sites. Chromium only exposes a distinct
        // DevTools iframe target for a frame in a separate renderer.
        const frame = await until(async function outOfProcessFrame() {
            return (await targets()).find(t => t.type === 'iframe' && t.url.startsWith('http://localhost:'))
        })
        assert.notEqual(frame.targetId, page.targetId)
        const processes = (await browser('SystemInfo.getProcessInfo')).processInfo
        const renderers = processes.filter(p => p.type === 'renderer').map(p => String(p.id))
        assert(renderers.length >= 2)
        execFileSync('python3', ['-c', `
import ctypes, sys
check = ctypes.CDLL("/usr/lib/libsandbox.dylib").sandbox_check
for pid in sys.argv[1:]:
    if check(int(pid), None, 0) != 1:
        sys.exit("Could not confirm renderer sandbox for " + pid)
`, ...renderers])
        console.log('Cross-site iframe isolated. Sandboxed renderers:', renderers.length)
    })
})
