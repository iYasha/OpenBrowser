// The engine test build's checks (docs/chromium-engine.md, step 1). With --openbrowser-spike, the browser
// process runs them once Chrome has started and prints "OPENBROWSER-SPIKE PASS|FAIL <check>" lines, then quits.
#ifndef OPENBROWSER_SPIKE_CHECKS_H_
#define OPENBROWSER_SPIKE_CHECKS_H_

#include <memory>

class ChromeBrowserMainExtraParts;

namespace openbrowser {

std::unique_ptr<ChromeBrowserMainExtraParts> MakeSpikeParts();

}  // namespace openbrowser

#endif  // OPENBROWSER_SPIKE_CHECKS_H_
