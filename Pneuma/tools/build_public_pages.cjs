// Create readable, public policy pages without loading Flutter or requiring login.
// Community Rules come from the app's text so published and in-app rules agree.
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const destination = path.resolve(process.argv[2] || path.join(root, 'build/hosting'));
const allowedRoot = path.join(root, 'build') + path.sep;
if (!destination.startsWith(allowedRoot)) throw new Error('Policy output must stay within the project build directory.');
const content = JSON.parse(fs.readFileSync(path.join(root, 'policies/pages.json'), 'utf8'));
const screen = fs.readFileSync(path.join(root, 'lib/screens/community_screens.dart'), 'utf8');
const model = fs.readFileSync(path.join(root, 'lib/models/community_safety.dart'), 'utf8');
const contact = fs.readFileSync(path.join(root, 'lib/config/contact.dart'), 'utf8');
const rulesMatch = screen.match(/const communityRulesText\s*=\s*'''([\s\S]*?)''';/);
const versionMatch = model.match(/communityRulesVersion\s*=\s*'([^']+)'/);
const emailMatch = contact.match(/contactEmail\s*=\s*'([^']+)'/);
if (!rulesMatch || !versionMatch || !emailMatch) throw new Error('Community Rules source could not be read.');
const rules = rulesMatch[1].replaceAll('$communityRulesVersion', versionMatch[1]).replaceAll('$contactEmail', emailMatch[1]);
const escape = value => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');
const nav = content.pages.map(page => `<a href="/${escape(page.slug)}/">${escape(page.title)}</a>`).join('');
function layout(title, summary, body, effectiveDate = content.effectiveDate) {
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex"><meta name="description" content="${escape(summary)}"><title>${escape(title)} · PneumaLight</title><link rel="stylesheet" href="/policies.css"></head>
<body><a class="skip" href="#main">Skip to content</a><header><a class="brand" href="/">Pneuma<span>by PneumaLight</span></a><a class="app-link" href="/">Open app</a></header>
<main id="main"><p class="eyebrow">PneumaLight · Community and privacy</p><h1>${escape(title)}</h1><p class="summary">${escape(summary)}</p><p class="date">Effective ${escape(effectiveDate)}</p>${body}</main>
<footer><nav aria-label="Policies and support">${nav}</nav><p>${escape(content.operator)} · <a href="mailto:${escape(emailMatch[1])}">${escape(emailMatch[1])}</a></p></footer></body></html>`;
}
for (const page of content.pages) {
  if (!/^[a-z-]+$/.test(page.slug)) throw new Error('Invalid policy path.');
  let body = '';
  if (page.communityRules) body += `<section class="rules">${rules.split(/\n\s*\n/).map(paragraph => `<p>${escape(paragraph).replaceAll('\n', '<br>')}</p>`).join('')}</section>`;
  for (const section of page.sections) {
    body += `<section><h2>${escape(section.heading)}</h2>`;
    body += (section.paragraphs || []).map(paragraph => `<p>${escape(paragraph)}</p>`).join('');
    if (section.items) body += `<ul>${section.items.map(item => `<li>${escape(item)}</li>`).join('')}</ul>`;
    if (section.links) body += `<div class="links">${section.links.map(link => `<a href="${escape(link.href)}">${escape(link.label)}</a>`).join('')}</div>`;
    body += '</section>';
  }
  const directory = path.join(destination, page.slug);
  fs.mkdirSync(directory, {recursive: true});
  fs.writeFileSync(path.join(directory, 'index.html'), layout(page.title, page.summary, body, page.effectiveDate));
}
fs.mkdirSync(path.join(destination, 'legal'), {recursive: true});
fs.writeFileSync(path.join(destination, 'legal/index.html'), layout('Policies and support', 'Read Pneuma’s privacy, community, safety, and account-deletion information.', `<div class="cards">${content.pages.map(page => `<a class="card" href="/${page.slug}/"><h2>${escape(page.title)}</h2><p>${escape(page.summary)}</p></a>`).join('')}</div>`));
fs.copyFileSync(path.join(root, 'policies/policies.css'), path.join(destination, 'policies.css'));
console.log(`Public policy pages ready (${content.pages.length + 1} pages).`);
