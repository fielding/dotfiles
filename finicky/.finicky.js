// Finicky routes every link macOS opens. Links clicked in Rex go to a browser pane
// beside the focused Rex pane (Rex Link Opener.app → rex-link-open); everything else
// goes to Chrome, which has the logins.
export default {
  defaultBrowser: "Google Chrome",
  options: {
    checkForUpdates: false,
  },
  handlers: [
    {
      match: (url, { opener }) => opener?.bundleId === "com.superlogical.rex",
      browser: "com.fielding.rex-link-opener",
    },
  ],
};
