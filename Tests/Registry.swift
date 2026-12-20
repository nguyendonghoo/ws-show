// Each test file adds its entry here.
func runAllSuites() {
    run("store", storeTests)
    run("transport", transportTests)
    run("gain", gainPreflightTests)
    run("importer", importerTests)
    run("editing", editingTests)
    run("device", deviceFallbackTests)
    run("remove", removeMediaTests)
    run("script", scriptSpecTests)
    run("external", externalEditTransportTests)
}
