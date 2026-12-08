// Finicky routes every link macOS opens. Rules are tried in order; the first match wins.
//
// Logins always go to Chrome, where the sessions live (gcloud to the gcp.venice.ai
// profile). Other links clicked in Rex go to a browser pane beside the focused Rex
// pane (Rex Link Opener.app → rex-link-open). Everything else goes to Chrome.

const chrome = (profile) => ({ name: "Google Chrome", profile });

// Profiles as Chrome names them, keyed by the account's email domain.
const profileForDomain = {
  "gcp.venice.ai": "gcp.venice.ai",
  "venice.ai": "venice.ai",
  "justfielding.com": "justfielding.com",
};

// gcloud auth login and application-default login both ask Google for cloud-platform.
const isGcloudLogin = (url) =>
  url.host === "accounts.google.com" &&
  (url.searchParams.get("scope") ?? "").includes("cloud-platform");

const loginHintDomain = (url) => {
  const hint = url.searchParams.get("login_hint") ?? url.searchParams.get("email") ?? "";
  return hint.includes("@") ? hint.split("@")[1].toLowerCase() : null;
};

const authHosts = [
  "accounts.google.com",
  "login.microsoftonline.com",
  "appleid.apple.com",
  "auth.openai.com",
  "id.atlassian.com",
];

const isLogin = (url) =>
  authHosts.includes(url.host) ||
  /\.(okta|auth0|onelogin)\.com$/.test(url.host) ||
  url.searchParams.has("response_type") ||
  (url.searchParams.has("client_id") && url.searchParams.has("redirect_uri")) ||
  /\/(oauth2?|authorize|login|signin|sign-in|sso|saml|device)(\/|$)/i.test(url.pathname);

export default {
  defaultBrowser: "Google Chrome",
  options: {
    checkForUpdates: false,
  },
  handlers: [
    {
      match: isGcloudLogin,
      browser: chrome("gcp.venice.ai"),
    },
    {
      match: (url) => isLogin(url) && profileForDomain[loginHintDomain(url)] !== undefined,
      browser: (url) => chrome(profileForDomain[loginHintDomain(url)]),
    },
    {
      match: isLogin,
      browser: "Google Chrome",
    },
    {
      match: (url, { opener }) => opener?.bundleId === "com.superlogical.rex",
      browser: "com.fielding.rex-link-opener",
    },
  ],
};
