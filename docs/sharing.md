# Privacy and sharing

OpenBrowser has no install check-in, usage reporting service or automatic crash upload.
Legacy reporting preferences are ignored. Diagnostics are exported locally only when
requested. The browser still accesses sites, search engines and enabled online services
such as Safe Browsing. Release builds check GitHub for available updates about
every eight hours. GitHub receives those requests and any update downloads.
Sparkle system profiling is off. Regular source builds have no release feed.

Shared Boosts, Easels and folders carry their contents in the link. Anyone with
the link can read those contents. OpenBrowser generates local app links without
a web relay.

## Semantic History Search

In Settings → AI → Max, turn on Semantic History Search to find pages by meaning
in ⌘T. It starts off on each Mac. Turn On Max and Turn On All also enable it.
Apple’s Natural Language framework processes
titles and addresses from existing history. For pages you visit after enabling it,
OpenBrowser can also use the description, headings and short passages from the
loaded page. These can contain personal information. It never reloads pages to
index them and skips incognito browsing.

The index stores numeric representations of text and hashed identifiers on this
Mac, separately for each profile. It does not save a copy of the page text. You
can exclude a site and its subdomains, delete individual history results, or
clear history. Turning off this feature or Max deletes the index and keeps ordinary
history. The index, setting and site exclusions stay on this Mac.

Semantic matching runs locally. If search suggestions are enabled separately,
the command bar can still send what you type to your search engine.
