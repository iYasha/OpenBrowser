// From the repo root, run scripts/dev.sh --bundle, then node Tests/check-storage.mjs.
// Both copies use the same disposable Keychain item.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createCipheriv, createHash, pbkdf2Sync} from 'node:crypto'
import fs from 'node:fs'
import {join} from 'node:path'
import {profile, until} from './security-profile.mjs'

const user = 'openbrowser-test'
const password = 'openbrowser-synthetic-password'
const cookie = 'synthetic-cookie'
const host = '127.0.0.1'

// Compare only synthetic rows in the newly created directory. Chrome prepends
// a hash of the host to v24 cookie payloads before encrypting them.
function checkRow(folder, database, table, column, selector, value, plain) {
    const row = execFileSync('python3', ['-c', `
import pathlib, sqlite3, sys
path, query, value = sys.argv[1:]
with sqlite3.connect(pathlib.Path(path).as_uri() + "?mode=ro", uri=True) as db:
    result, = db.execute(query, (value,)).fetchall()
    sys.stdout.buffer.write(result[0])
`, join(folder, database), 'SELECT ' + column + ' FROM ' + table + ' WHERE ' + selector + '=?', value])
    assert(row.subarray(0, 3).equals(Buffer.from('v10')))
    assert(!row.includes(Buffer.from(password)) && !row.includes(Buffer.from(cookie)))
    const legacyKey = pbkdf2Sync('mock_password', 'saltysalt', 1003, 16, 'sha1')
    const legacy = createCipheriv('aes-128-cbc', legacyKey, Buffer.alloc(16, 32))
    assert(!row.subarray(3).equals(Buffer.concat([legacy.update(plain), legacy.final()])))
    return createHash('sha256').update(row).digest('hex')
}

await profile(async ({run, chromium, url, useRebuiltDevApp}) => {
    const marker = join(chromium, 'OpenBrowser Storage')
    const folder = join(chromium, 'Default')
    const snapshot = () => [
        fs.readFileSync(marker).toString('hex'),
        checkRow(folder, 'Login Data', 'logins', 'password_value', 'username_value', user, Buffer.from(password)),
        checkRow(folder, 'Cookies', 'cookies', 'encrypted_value', 'name', 'ob_test',
            Buffer.concat([createHash('sha256').update(host).digest(), Buffer.from(cookie)]))
    ]
    async function check({tab, evaluate}, seed) {
        if (seed) await evaluate('document.cookie="ob_test=' + cookie + '; Max-Age=86400; SameSite=Lax"')
        assert(await evaluate('document.cookie.includes("ob_test=' + cookie + '")'), 'Persistent cookie missing')
        await tab('Page.navigate', {url: 'chrome://password-manager/passwords'})
        await until(async function passwordManager() {
            return evaluate('typeof chrome.passwordsPrivate === "object"')
        })
        if (seed) {
            const entry = {url, username: user, password, note: '', useAccountStore: false}
            await evaluate('chrome.passwordsPrivate.addPassword(' + JSON.stringify(entry) + ')')
        }
        await until(async function loginPresent() {
            return evaluate('chrome.passwordsPrivate.getSavedPasswordList().then(list => list.some(x => x.username === "' + user + '"))')
        })
    }
    await run(session => check(session, true))
    const before = snapshot()
    console.log('Synthetic password and cookie encrypted. Rebuilding OpenBrowserDev…')
    execFileSync('scripts/dev.sh', ['--bundle'], {stdio: 'inherit'})
    useRebuiltDevApp()
    await run(session => check(session, false))
    assert.deepEqual(snapshot(), before)
    fs.writeFileSync(marker, Buffer.alloc(32))
    await run(null, {reject: true})
    assert.deepEqual(snapshot().slice(1), before.slice(1))
    console.log('Encrypted login and cookie persisted. Mismatched binding refused without rewriting either row.')
}, 'OpenBrowserDev')
