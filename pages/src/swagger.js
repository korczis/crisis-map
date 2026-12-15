// The API explorer: Swagger UI, self-hosted, over the site's own openapi.json. Deep links
// (#/<tag>/<operationId>) open one operation, so each capability page links to its own. The
// site is static, so requests are not sent from here: "Try it out" is off.
const html = document.documentElement;

// Swagger UI's own dark theme hangs on html.dark-mode: mirror the site's html.dark into it, now
// and whenever the theme toggle flips it.
const follow = () => html.classList.toggle('dark-mode', html.classList.contains('dark'));
follow();
new MutationObserver(follow).observe(html, { attributes: true, attributeFilter: ['class'] });

// Two changes to Swagger UI's components. An operation's summary is one button, and Swagger UI
// puts its deep link (an <a>) inside it, a nested control that assistive technology cannot
// reach: the path is shown as text, and deep links keep working, read from the address on load.
// Its info block repeats the page's own header with a second <h1>: the page says it once.
const fitted = () => ({
  wrapComponents: {
    DeepLink: (Original, system) => (props) =>
      system.React.createElement('span', null, props.text),
    InfoContainer: () => () => null,
  },
});

window.SwaggerUIBundle({
  url: new URL('openapi.json', document.baseURI).href,
  dom_id: '#swagger',
  deepLinking: true,
  supportedSubmitMethods: [],
  defaultModelsExpandDepth: -1,
  // Highlighted examples colour numbers and strings below 4.5:1; plain text keeps AA.
  syntaxHighlight: { activated: false },
  plugins: [fitted],
});

// The example picker of a response is a <select> without a name: give each one as it appears.
const swagger = document.getElementById('swagger');
new MutationObserver(() => {
  for (const select of swagger.querySelectorAll('.examples-select select:not([aria-label])')) {
    select.setAttribute('aria-label', 'Example');
  }
}).observe(swagger, { childList: true, subtree: true });
