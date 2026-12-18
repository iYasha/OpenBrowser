// The engine test build's app (docs/chromium-engine.md, step 1): a bare executable that hands the process
// to Chrome's framework through OpenBrowser's entry point. Links the framework at launch, as OpenBrowser's CEF helper did.
extern "C" int OpenBrowserEngineMain(int argc, const char** argv);

int main(int argc, const char** argv) {
  return OpenBrowserEngineMain(argc, argv);
}
