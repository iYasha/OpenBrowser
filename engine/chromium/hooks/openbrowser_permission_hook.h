// OpenBrowser's hook into Chrome's permission prompts (engine/chromium in the OpenBrowser repository; patches/openbrowser-permissions.patch).
// //openbrowser sets it; Chrome never does.
#ifndef CHROME_BROWSER_OPENBROWSER_PERMISSION_HOOK_H_
#define CHROME_BROWSER_OPENBROWSER_PERMISSION_HOOK_H_

#include <memory>

#include "components/permissions/permission_prompt.h"

namespace openbrowser {

// The prompt for a page of OpenBrowser's: OpenBrowser's own (its app asks), or nullptr for a page that isn't OpenBrowser's, which gets
// Chrome's.
using PermissionPromptHook = std::unique_ptr<permissions::PermissionPrompt> (*)(
    content::WebContents* web_contents,
    permissions::PermissionPrompt::Delegate* delegate);
inline PermissionPromptHook g_permission_prompt = nullptr;

}  // namespace openbrowser

#endif  // CHROME_BROWSER_OPENBROWSER_PERMISSION_HOOK_H_
