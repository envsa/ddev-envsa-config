// #ddev-generated
export default class BrowserResolver {
    onBegin(config) {
        const browsers = new Set();

        for (const { use } of config.projects) {
            browsers.add(
                use.channel ??
                use.browserName ??
                use.defaultBrowserType ??
                "chromium"
            );
        }

        if (!browsers.size) {
            throw new Error("No Playwright browsers resolved.");
        }

        console.log([...browsers].sort().join(" "));
    }
}

