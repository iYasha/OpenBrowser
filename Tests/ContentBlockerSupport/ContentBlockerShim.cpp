#include "ContentBlockerShim.h"
#include "OpenBrowserContentBlocker.h"

extern "C" size_t openbrowser_blocker_load(const char* text) {
    openbrowser_blocker::Publish(openbrowser_blocker::ParseList(text));
    openbrowser_blocker::Enabled().store(true);
    return openbrowser_blocker::Count();
}

extern "C" bool openbrowser_blocker_should_block(const char* request_host, const char* page_host) {
    return openbrowser_blocker::ShouldBlock(openbrowser_blocker::NormalizeHost(request_host), openbrowser_blocker::NormalizeHost(page_host));
}
