// Google’s benign test page, listed at https://testsafebrowsing.appspot.com/.
// Chromium schedules the first list request one to five minutes after startup.
// Never print request URLs or headers. They may contain an API key.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {join} from 'node:path'
import {setTimeout as wait} from 'node:timers/promises'
import {profile} from './security-profile.mjs'

function listStatus(log) {
    const sources = new Set()
    let status
    // NetLog is still being written during the polling loop. Ignore partial lines.
    for (const line of fs.readFileSync(log, 'utf8').split('\n')) {
        let event
        try { event = JSON.parse(line.replace(/,$/, '')) } catch { continue }
        const id = event?.source?.id
        if (!id) continue
        if (event.params?.url?.startsWith('https://safebrowsing.googleapis.com/v4/threatListUpdates:fetch')) {
            sources.add(id)
        }
        if (sources.has(id)) {
            const match = JSON.stringify(event.params ?? {}).match(/HTTP\/[\d.]+ (\d{3})/)
            if (match) status = Number(match[1])
        }
    }
    return status
}

await profile(async ({run, root, chromium}) => {
    const log = join(root, 'net.json')
    const updated = () => ['OpenBrowserListsUpdated', 'CraListsUpdated'].some(file =>
        fs.existsSync(join(chromium, 'Safe Browsing', file)))
    let warning = false
    await run(async ({tab, evaluate}) => {
        const deadline = Date.now() + 330000
        while (Date.now() < deadline && !updated()) {
            await wait(4000)
            if (fs.existsSync(log) && listStatus(log) >= 400) break
        }
        await tab('Page.enable')
        await tab('Page.navigate', {url: 'https://testsafebrowsing.appspot.com/s/phishing.html'})
        for (let n = 0; n < 20; n++) {
            await wait(500)
            const result = await evaluate(`({
                example: document.body?.innerText.includes("Phishing Page Example"),
                warning: document.body?.classList.contains("safe-browsing") &&
                         !!document.querySelector("#main-frame-error")
            })`)
            if (result?.example || result?.warning) {
                warning = result.warning
                break
            }
        }
    }, {netLog: true})
    const status = listStatus(log)
    console.log('List update HTTP', status ?? 'unknown', '| update marker', updated(),
                '| phishing warning', warning)
    assert(status === 200 && updated() && warning,
        'Safe Browsing unverified. Check the Google API key, API access and network.')
})
