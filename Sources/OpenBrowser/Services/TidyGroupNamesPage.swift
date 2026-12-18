import Foundation
import OpenBrowserCEF

extension AppDelegate {
    /// Only read the already loaded document. Never wake a tab, navigate or fetch its URL again.
    func readGroupNamePage(_ tab: UUID, url: String, completion: @escaping @MainActor (String?) -> Void) {
        guard AskOnPageContent.supportsURL(url), let rt = runtime(for: tab),
              let group = LinkGroupFolder.group(of: tab, item: store.item) else { return completion(nil) }
        let revision = rt.navigationRevision
        let current = { [weak self, weak rt] in
            MainActor.assumeIsolated {
                guard let self, let rt, self.runtime(for: tab) === rt, rt.navigationRevision == revision,
                      !rt.discarded, rt.browser.isCreated, !rt.browser.isClosed, !rt.browser.isIncognito,
                      rt.browser.currentURL == url, rt.browser.profilePath == self.store.profilePath(item: tab),
                      self.store.settings.tidyGroupNames, self.store.settings.groupNamePageText,
                      !self.store.isIncognito(item: tab) else { return false }
                return LinkGroupFolder.group(of: tab, item: self.store.item) == group
            }
        }
        guard current() else { return completion(nil) }
        let params = BrowserManager.jsonObjectString(["expression": AskOnPageContent.groupMarkdownScript, "returnByValue": true])
        rt.browser.evaluate(inIsolatedWorld: PageScript.world, params: params, ifCurrent: current) { result, error in
            DispatchQueue.main.async {
                guard error == nil, current() else { return completion(nil) }
                completion(AskOnPageContent.page(evaluation: result, expectedURL: url)?.text)
            }
        }
    }
}
