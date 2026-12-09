/* The terms and privacy pages, in English and French. They change whenever
 * the app's behaviour does. */
"use strict";

/* The contact address is configuration, not text: NUMMLY_CONTACT on the
 * server, or the fallback below. */
/* Values from the environment are escaped: they land inside HTML. */
const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) =>
  ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const CONTACT = escapeHtml(process.env.NUMMLY_CONTACT || "contact@nummly.example");
const OFFICER_EN = escapeHtml(process.env.NUMMLY_PRIVACY_OFFICER || "the founder of Nummly");
const OFFICER_FR = escapeHtml(process.env.NUMMLY_PRIVACY_OFFICER || "le fondateur de Nummly");

const TEMPLATE = (title, body, lang) => `<!DOCTYPE html>
<html lang="${lang || "en"}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title} — Nummly</title>
<style>
  :root { color-scheme: light dark; }
  body {
    font: 16px/1.65 -apple-system, BlinkMacSystemFont, "Segoe UI", system-ui, sans-serif;
    max-width: 44rem; margin: 0 auto; padding: 2.5rem 1.25rem 5rem;
    color: #1B211B; background: #F1F3EC;
  }
  @media (prefers-color-scheme: dark) { body { color: #EDEFE8; background: #14180F; } }
  h1 { font-size: 1.9rem; letter-spacing: -0.02em; margin-bottom: .25rem; }
  h2 { font-size: 1.15rem; margin-top: 2.2rem; }
  .updated { color: #7A3557; font-weight: 600; font-size: .9rem; }
  .notice {
    background: rgba(122,53,87,.09); border-radius: 14px;
    padding: 1rem 1.15rem; margin: 1.5rem 0;
  }
  ul { padding-left: 1.15rem; }
  li { margin: .4rem 0; }
  a { color: #7A3557; }
  footer { margin-top: 3rem; font-size: .85rem; opacity: .7; }
</style>
</head>
<body>
${body}
<footer>
  ${lang === "fr"
    ? 'Nummly · <a href="/fr/terms">Conditions d\'utilisation</a> · <a href="/fr/privacy">Politique de confidentialité</a>'
    : 'Nummly · <a href="/en/terms">Terms of Use</a> · <a href="/en/privacy">Privacy Policy</a>'}
</footer>
</body>
</html>`;

const UPDATED_EN = "December 2026";
const UPDATED_FR = "décembre 2026";

const TERMS_EN = TEMPLATE("Terms of Use", `
<h1>Terms of Use</h1>
<p class="updated">Last updated: ${UPDATED_EN}</p>

<div class="notice">
  <strong>Nummly is not medical advice.</strong> Ingredient swaps and age
  guidance come from deterministic tables built as a starting point. They are
  not a diagnosis, a treatment, or a substitute for a professional. If your
  child has a diagnosed food allergy, your allergist's plan always takes
  precedence over anything this app shows you.
  <br><br>
  <strong>If you see signs of a severe allergic reaction, call 911</strong>
  (or your local emergency number) at once, and follow your child's emergency
  plan.
</div>

<h2>The agreement</h2>
<p>These terms are an agreement between you and Nummly ("we"). By using the
app, you accept them. Nummly is made for parents and caregivers: you must be an
adult — the age of majority where you live — to create an account or
subscribe.</p>

<h2>What the app does</h2>
<p>Nummly adapts recipes to a child's food allergies and age. It removes
avoided allergens, proposes replacements, and flags age-related preparation
guidance. Every safety decision comes from versioned tables, not from a
language model.</p>
<p>First tastes is a log you keep of when your child tried a food family and
what you noticed. It gives no advice on when or how to introduce a food; that
belongs to your child's health professional.</p>

<h2>What you must still do</h2>
<ul>
  <li><strong>Read labels.</strong> Product formulations change without notice.
      When the app cannot identify an ingredient, it says so rather than
      guessing — treat that as a signal to check yourself.</li>
  <li><strong>Introduce new foods as your professional advised.</strong> The app
      does not know your child's history.</li>
  <li><strong>Supervise eating.</strong> Choking guidance in the app is general;
      children differ.</li>
</ul>

<h2>Limits of the recipe content</h2>
<p>Recipes may be drafted with the help of automated tools and reviewed before
publication. Some have not been cooked in a test kitchen. A recipe may
therefore turn out poorly — the safety rules (allergens, age limits) are
deterministic and tested, but taste, rise and texture are not guaranteed.</p>
<p>Each recipe photo is either generated with artificial intelligence or a real
photo of the dish. Either way, it can differ from the dish you make. The
ingredients, the quantities and the allergen verdict never come from a photo —
they come from the recipe itself.</p>

<h2>Product scanning</h2>
<p>When you scan a barcode, the app sends that barcode to our server, which
looks it up in <a href="https://world.openfoodfacts.org">Open Food Facts</a>,
an open database maintained by contributors, and, when that has no answer, in
copies our server keeps of Open Food Facts' Canadian products and of USDA
FoodData Central. When our server cannot be reached, the app looks in a copy of
Open Food Facts' Canadian products stored on your phone and says the answer
comes from that offline copy, with its date. That data may be incomplete or out
of date. Nummly works out allergens from the ingredient list rather than
trusting the database's own allergen tags, but it cannot guarantee the list
itself is accurate. The label on the package is always the authority.</p>

<h2>Accounts and ratings</h2>
<p>An account is optional. Sign in with Apple only lets your star ratings count
in the shared ranking; your children's profiles are never part of it. Ratings
are shown only as totals, by age band. We may remove ratings that look abusive
or automated. You can delete your account at any time in Settings.</p>

<h2>Subscription and free trial</h2>
<p>The engine, the swap tables, the age guidance, the scanner and the free
recipes do not require a subscription. A paid subscription adds what the app
describes before you buy, including fourteen new recipes every Monday. On iOS,
subscriptions are sold and billed by Apple; they renew automatically unless
cancelled at least 24 hours before the end of the period, and are managed in
your Apple account settings.</p>
<p>When the App Store offers a free trial, the paid subscription starts at the
end of the trial unless you cancel at least 24 hours before it ends. A trial is
offered once per Apple account. Prices are shown in the app and the App Store
before you buy; a price change follows Apple's process, which informs you
beforehand.</p>
<p>Refunds for purchases made through the App Store are handled by Apple under
Apple's own refund terms; request one from your Apple account or at
reportaproblem.apple.com.</p>

<h2>Licence and acceptable use</h2>
<p>We grant you a personal, non-transferable licence to use the app on the
Apple devices you own or control, as Apple's Usage Rules allow. You may not
copy, resell or publish the recipes, photos or characters; collect content in
bulk or by automated means; interfere with the server; or use the app for
anything unlawful.</p>

<h2>Intellectual property</h2>
<p>The recipes, photos, texts, Miette and the other characters, and the app
itself belong to Nummly or its licensors. Product data comes from Open Food
Facts under the Open Database License (ODbL).</p>

<h2>Changes to the service</h2>
<p>We may change, suspend or discontinue part of the service. Content already
downloaded to your device remains usable offline.</p>

<h2>Changes to these terms</h2>
<p>The date at the top changes with every revision. Before a change that
affects a subscription takes effect, we tell you at least 30 days ahead, in
writing, what changes and from when; you may then cancel without charge.</p>

<h2>Liability</h2>
<p>Nummly is provided as is. To the extent permitted by law, we are not liable
for indirect or consequential damages arising from use of the app. Nothing here
limits liability that cannot be limited by law. Consumers in Québec keep every
right the Consumer Protection Act gives them, including its legal warranties;
consumers elsewhere keep the rights their own law grants and that a contract
cannot remove.</p>

<h2>Apple</h2>
<p>These terms are between you and Nummly, not Apple. Apple has no obligation
to provide maintenance or support for the app and is not responsible for it or
its content, including any claim about product liability, legal or regulatory
compliance, consumer protection, or intellectual property. If the app fails to
conform to an applicable warranty, you may notify Apple, which will refund the
purchase price, if any; Apple has no other warranty obligation regarding the
app. Apple and its subsidiaries are third-party beneficiaries of these terms
and may enforce them against you. You confirm that you are not located in a
country under a U.S. Government embargo and are not on a U.S. Government list
of prohibited or restricted parties.</p>

<h2>Governing law</h2>
<p>These terms are governed by the laws of the province of Québec and the
federal laws of Canada applicable therein. This choice does not take away the
protection of the law where you live, nor the right of a Québec consumer to
bring a claim before a court of Québec. The French version of these terms is
available at <a href="/fr/terms">/fr/terms</a>.</p>

<h2>Contact</h2>
<p>Questions about these terms: <a href="mailto:${CONTACT}">${CONTACT}</a></p>
`);

const PRIVACY_EN = TEMPLATE("Privacy Policy", `
<h1>Privacy Policy</h1>
<p class="updated">Last updated: ${UPDATED_EN}</p>

<div class="notice">
  <strong>Your children's profiles never leave your device.</strong> First name
  and avoided allergens are stored in the app's own container on your phone, and
  no server route receives them. The age travels only with a rating or a request
  for the Top rated list, and the server keeps no more than an age band (6–8,
  9–11, 12–23, 24–47 months, or 48 and up). This is not a promise about intent —
  it is how the code is written, and it is what we declare in the App Store
  privacy labels.
</div>

<h2>What we collect</h2>
<ul>
  <li><strong>Sign in with Apple identifier</strong> — only if you sign in, so
      that one person's rating counts once. Nummly asks Apple for no name and no
      email address. A token Apple provides is kept so that deleting your
      account also revokes the sign-in at Apple.</li>
  <li><strong>Your ratings</strong> — the recipe, the stars and the age band,
      filed under a scrambled form of that identifier.</li>
  <li><strong>Your subscription</strong> — Apple's transaction number, its
      status and the end of its period, used to verify that a subscription is
      active. Notices Apple sends us about a subscription are kept under that
      transaction number.</li>
  <li><strong>The barcodes you scan</strong> — sent to our server only to find
      the product, never linked to you or to your account.</li>
  <li><strong>Your IP address</strong> — used for about a minute, in memory, to
      limit abuse; it is not written to our database. Our host may keep
      short-lived technical logs of requests for operation and security.</li>
</ul>

<h2>What we do not collect</h2>
<ul>
  <li>Your children's names or allergens, or their exact age</li>
  <li>Location, contacts, photos, or health records</li>
  <li>Analytics, advertising identifiers, or behavioural tracking</li>
  <li>Camera images — the camera reads a barcode on your phone; no image is
      kept or sent</li>
</ul>
<p>We do not sell or share personal information, and we do not use it for
targeted advertising.</p>

<h2>Barcode scanning</h2>
<p>When you scan a barcode, the app sends it to our server, which forwards it
to Open Food Facts and returns the result. Open Food Facts receives the barcode
from our server, never your address or your device. The product's information
is cached on our server and refreshed after 30 days (one day when nothing was
found), filed by barcode only, never with who asked. When Open Food Facts has
no answer, our server looks in copies it keeps of Open Food Facts' Canadian
products and of USDA FoodData Central; the barcode goes nowhere else. When our
server cannot be reached, the app looks in a copy stored on your phone, and the
barcode does not leave it.</p>
<p>Product information comes from
<a href="https://world.openfoodfacts.org">Open Food Facts</a> under the
<a href="https://opendatacommons.org/licenses/odbl/1-0/">Open Database License
(ODbL)</a>, and, for products sold in the United States, from
<a href="https://fdc.nal.usda.gov">USDA FoodData Central</a>, which is in the
public domain. The subset we cache is available on request under the same
licence. Allergens are worked out from the printed ingredient list by our own
catalogue, at the moment you scan; a database's own allergen tags are treated
as indicative only, never as the answer.</p>

<h2>On your device</h2>
<p>Profiles, saved recipes, notes, the products you scanned and the first-tastes
log stay on your phone. Notifications are
scheduled on the phone itself; nothing is sent to us. Your phone's backups
(iCloud or a computer) may include this data under your Apple account, as
Apple's own policy describes. Deleting the app removes it from the device — we
have no copy to restore.</p>

<h2>Who processes data for us</h2>
<ul>
  <li><strong>Apple</strong> — Sign in with Apple, purchases and subscriptions,
      under Apple's privacy policy.</li>
  <li><strong>Railway</strong> — hosts our server and its storage.</li>
  <li><strong>Open Food Facts</strong> — receives scanned barcodes from our
      server, as described above.</li>
</ul>

<h2>Where data is held</h2>
<p>Your account, its ratings and its sessions are stored on servers operated by
Railway, which may be located outside Québec, including in the United States.
Information held outside Québec may be subject to the laws of that place.</p>

<h2>How long we keep it</h2>
<ul>
  <li>Account and ratings — until you delete the account; deletion in the app
      removes them at once.</li>
  <li>Sessions — a sign-in lasts 30 days; its record is erased with the
      account.</li>
  <li>Product cache — refreshed after 30 days, one day for a barcode that was
      not found; it holds no personal information.</li>
  <li>IP address — about a minute, in memory.</li>
</ul>

<h2>Security</h2>
<p>Connections are encrypted. Session tokens are stored only as hashes, and
rating identifiers are scrambled. If an incident creates a risk of serious
injury, we notify the people concerned and Québec's Commission d'accès à
l'information, as the law requires.</p>

<h2>Children</h2>
<p>Nummly is intended for parents and caregivers, not for children. It is not
directed to children under 13, and we do not knowingly collect personal
information from them. Information about a child that a parent enters into the
app stays on that parent's device.</p>

<h2>Person in charge of personal information</h2>
<p>Under Québec's Act respecting the protection of personal information in the
private sector (Law 25), the person in charge of personal information is
${OFFICER_EN}, reachable at <a href="mailto:${CONTACT}">${CONTACT}</a>. The
French version of this policy is available at <a href="/fr/privacy">/fr/privacy</a>.</p>

<h2>Your rights</h2>
<p>You may ask to see the data tied to your account, to correct it, to receive
it in a structured, commonly used format, or to have it deleted. Settings,
Account, Delete account erases it entirely, at once; you can also ask us to.
You may withdraw your consent at any time by deleting your account. Write to
<a href="mailto:${CONTACT}">${CONTACT}</a>; we answer within 30 days. In
Québec, you may also file a complaint with the Commission d'accès à
l'information. Residents of the United States may make the same requests the
same way, whatever their state.</p>

<h2>Changes</h2>
<p>If this policy changes, the date at the top changes with it. A material
change is also announced in the app's update notes on the App Store.</p>
`);

const TERMS_FR = TEMPLATE("Conditions d'utilisation", `
<h1>Conditions d'utilisation</h1>
<p class="updated">Dernière mise à jour : ${UPDATED_FR}</p>

<div class="notice">
  <strong>Nummly n'est pas un avis médical.</strong> Les substitutions d'ingrédients et
  les repères par âge proviennent de tables déterministes conçues comme point de
  départ. Ce n'est ni un diagnostic, ni un traitement, ni un substitut à un
  professionnel. Si votre enfant a une allergie alimentaire diagnostiquée, le plan
  de votre allergologue a toujours préséance sur ce que l'application vous montre.
  <br><br>
  <strong>Devant des signes de réaction allergique grave, composez le 911</strong>
  (ou le numéro d'urgence local) sans attendre, et suivez le plan d'urgence de
  votre enfant.
</div>

<h2>L'entente</h2>
<p>Les présentes conditions sont une entente entre vous et Nummly (« nous »). En
utilisant l'application, vous les acceptez. Nummly s'adresse aux parents et aux
personnes qui prennent soin d'enfants : vous devez être majeur là où vous
habitez pour créer un compte ou vous abonner.</p>

<h2>Ce que fait l'application</h2>
<p>Nummly adapte des recettes aux allergies alimentaires et à l'âge d'un enfant.
Elle retire les allergènes évités, propose des remplacements et signale les
repères de préparation liés à l'âge. Chaque décision de sécurité vient de tables
versionnées, pas d'un modèle de langage.</p>
<p>Premiers essais est un journal que vous tenez : quand votre enfant a goûté une
famille d'aliments et ce que vous avez remarqué. Il ne donne aucun conseil sur le
moment ou la façon d'introduire un aliment ; cela relève du professionnel de la
santé de votre enfant.</p>

<h2>Ce que vous devez toujours faire</h2>
<ul>
  <li><strong>Lire les étiquettes.</strong> Les formulations des produits changent sans
      préavis. Quand l'application ne peut pas identifier un ingrédient, elle le dit
      au lieu de deviner — prenez-le comme un signal de vérifier vous-même.</li>
  <li><strong>Introduire les nouveaux aliments</strong> comme votre professionnel l'a
      conseillé. L'application ne connaît pas l'historique de votre enfant.</li>
  <li><strong>Surveiller les repas.</strong> Les repères sur l'étouffement sont
      généraux ; chaque enfant est différent.</li>
</ul>

<h2>Limites du contenu des recettes</h2>
<p>Les recettes peuvent être rédigées avec l'aide d'outils automatisés et relues
avant publication. Certaines n'ont pas été cuisinées en cuisine d'essai. Une
recette peut donc décevoir — les règles de sécurité (allergènes, limites d'âge)
sont déterministes et testées, mais le goût, la levée et la texture ne sont pas
garantis.</p>
<p>Chaque photo de recette est soit générée par l'intelligence artificielle, soit
une vraie photo du plat. Dans les deux cas, elle peut différer du plat que vous
préparez. Les ingrédients, les quantités et le verdict sur les allergènes ne
viennent jamais d'une photo — ils viennent de la recette elle-même.</p>

<h2>Lecture de produits</h2>
<p>Quand vous lisez un code-barres, l'application l'envoie à notre serveur, qui le
cherche dans <a href="https://world.openfoodfacts.org">Open Food Facts</a>, une
base ouverte maintenue par des contributeurs, et, quand elle n'a pas de réponse,
dans les copies que notre serveur garde des produits canadiens d'Open Food Facts
et de USDA FoodData Central. Quand notre serveur est injoignable, l'application
cherche dans une copie des produits canadiens d'Open Food Facts gardée sur votre
téléphone et indique que la réponse vient de cette copie hors ligne, avec sa
date. Ces données peuvent être incomplètes ou périmées. Nummly déduit les allergènes de la liste d'ingrédients plutôt que de
se fier aux étiquettes d'allergènes de la base, mais ne peut pas garantir
l'exactitude de la liste elle-même. L'étiquette sur l'emballage fait toujours
autorité.</p>

<h2>Comptes et notes</h2>
<p>Un compte est facultatif. Se connecter avec Apple sert seulement à faire compter
vos notes dans le classement commun ; les profils de vos enfants n'en font jamais
partie. Les notes ne sont montrées qu'en totaux, par tranche d'âge. Nous pouvons
retirer des notes qui semblent abusives ou automatisées. Vous pouvez supprimer
votre compte en tout temps dans les Réglages.</p>

<h2>Abonnement et essai gratuit</h2>
<p>Le moteur, les tables de substitution, les repères par âge, le lecteur et les
recettes gratuites ne demandent pas d'abonnement. Un abonnement payant ajoute ce
que l'application décrit avant l'achat, dont quatorze nouvelles recettes chaque
lundi. Sur iOS, les abonnements sont vendus et facturés par Apple ; ils se
renouvellent automatiquement sauf annulation au moins 24 heures avant la fin de
la période, et se gèrent dans les réglages de votre compte Apple.</p>
<p>Quand l'App Store offre un essai gratuit, l'abonnement payant commence à la fin
de l'essai, sauf annulation au moins 24 heures avant qu'il se termine. Un essai
est offert une fois par compte Apple. Les prix sont affichés dans l'application et
l'App Store avant l'achat ; un changement de prix suit la procédure d'Apple, qui
vous en informe d'avance.</p>
<p>Les remboursements d'achats faits sur l'App Store sont traités par Apple selon
ses propres conditions ; demandez-les depuis votre compte Apple ou sur
reportaproblem.apple.com.</p>

<h2>Licence et usage permis</h2>
<p>Nous vous accordons une licence personnelle et non transférable d'utiliser
l'application sur les appareils Apple que vous possédez ou contrôlez, comme le
permettent les règles d'utilisation d'Apple. Vous ne pouvez pas copier, revendre
ou publier les recettes, les photos ou les personnages ; recueillir du contenu en
masse ou par des moyens automatisés ; nuire au serveur ; ni utiliser
l'application à des fins illégales.</p>

<h2>Propriété intellectuelle</h2>
<p>Les recettes, les photos, les textes, Miette et les autres personnages, ainsi
que l'application elle-même, appartiennent à Nummly ou à ses concédants. Les
données de produits proviennent d'Open Food Facts sous la licence Open Database
License (ODbL).</p>

<h2>Changements au service</h2>
<p>Nous pouvons modifier, suspendre ou cesser une partie du service. Le contenu
déjà téléchargé sur votre appareil reste utilisable hors ligne.</p>

<h2>Changements aux conditions</h2>
<p>La date en haut de page change à chaque révision. Avant qu'un changement
touchant un abonnement prenne effet, nous vous indiquons par écrit, au moins
30 jours d'avance, ce qui change et à partir de quand ; vous pouvez alors annuler
sans frais.</p>

<h2>Responsabilité</h2>
<p>Nummly est fournie telle quelle. Dans la mesure permise par la loi, nous ne
sommes pas responsables des dommages indirects ou consécutifs découlant de
l'utilisation de l'application. Rien ici ne limite une responsabilité qui ne peut
l'être en vertu de la loi. Les consommateurs du Québec conservent tous les droits
que leur donne la Loi sur la protection du consommateur, y compris ses garanties
légales ; ailleurs, les consommateurs conservent les droits que leur propre loi
leur accorde et qu'un contrat ne peut retirer.</p>

<h2>Apple</h2>
<p>Les présentes conditions lient vous et Nummly, et non Apple. Apple n'a aucune
obligation d'assurer l'entretien ou le soutien de l'application et n'en est pas
responsable, ni de son contenu, y compris toute réclamation liée à la
responsabilité du fait du produit, à la conformité légale ou réglementaire, à la
protection du consommateur ou à la propriété intellectuelle. Si l'application
n'est pas conforme à une garantie applicable, vous pouvez en aviser Apple, qui
remboursera le prix d'achat, le cas échéant ; Apple n'a aucune autre obligation
de garantie à l'égard de l'application. Apple et ses filiales sont des tiers
bénéficiaires des présentes conditions et peuvent les faire valoir contre vous.
Vous confirmez ne pas vous trouver dans un pays visé par un embargo du
gouvernement des États-Unis et ne pas figurer sur une liste de personnes
interdites ou restreintes de ce gouvernement.</p>

<h2>Droit applicable</h2>
<p>Les présentes conditions sont régies par les lois de la province de Québec et
les lois fédérales du Canada qui s'y appliquent. Ce choix ne vous retire pas la
protection de la loi de l'endroit où vous habitez, ni le droit d'un consommateur
du Québec de s'adresser à un tribunal du Québec. En cas de divergence entre les
versions, la version française prévaut pour les consommateurs du Québec.</p>

<h2>Contact</h2>
<p>Questions sur ces conditions : <a href="mailto:${CONTACT}">${CONTACT}</a></p>
`, "fr");

const PRIVACY_FR = TEMPLATE("Politique de confidentialité", `
<h1>Politique de confidentialité</h1>
<p class="updated">Dernière mise à jour : ${UPDATED_FR}</p>

<div class="notice">
  <strong>Les profils de vos enfants ne quittent jamais votre appareil.</strong> Le
  prénom et les allergènes évités sont stockés dans le conteneur de l'application,
  sur votre téléphone, et aucune route du serveur ne les reçoit. L'âge ne voyage
  qu'avec une note ou une demande de la liste Les mieux notées, et le serveur n'en
  garde qu'une tranche (6 à 8, 9 à 11, 12 à 23, 24 à 47 mois, ou 48 et plus). Ce
  n'est pas une promesse d'intention — c'est ainsi que le code est écrit, et c'est
  ce que nous déclarons dans les étiquettes de confidentialité de l'App Store.
</div>

<h2>Ce que nous recueillons</h2>
<ul>
  <li><strong>L'identifiant Se connecter avec Apple</strong> — seulement si vous
      vous connectez, pour que la note d'une personne compte une seule fois.
      Nummly ne demande à Apple ni nom ni adresse courriel. Un jeton fourni par
      Apple est conservé pour que la suppression de votre compte révoque aussi la
      connexion chez Apple.</li>
  <li><strong>Vos notes</strong> — la recette, les étoiles et la tranche d'âge,
      classées sous une forme brouillée de cet identifiant.</li>
  <li><strong>Votre abonnement</strong> — le numéro de transaction d'Apple, son
      état et la fin de sa période, pour vérifier qu'un abonnement est actif. Les
      avis qu'Apple nous envoie au sujet d'un abonnement sont conservés sous ce
      numéro de transaction.</li>
  <li><strong>Les codes-barres que vous lisez</strong> — envoyés à notre serveur
      seulement pour trouver le produit, jamais liés à vous ni à votre compte.</li>
  <li><strong>Votre adresse IP</strong> — utilisée environ une minute, en mémoire,
      pour limiter les abus ; elle n'est pas écrite dans notre base de données.
      Notre hébergeur peut conserver brièvement des journaux techniques des
      requêtes, pour l'exploitation et la sécurité.</li>
</ul>

<h2>Ce que nous ne recueillons pas</h2>
<ul>
  <li>Le prénom, les allergènes ou l'âge exact de vos enfants</li>
  <li>La localisation, les contacts, les photos ou les dossiers de santé</li>
  <li>Aucune analytique, aucun identifiant publicitaire, aucun suivi du comportement</li>
  <li>Les images de la caméra — la caméra lit le code-barres sur votre téléphone ;
      aucune image n'est conservée ni envoyée</li>
</ul>
<p>Nous ne vendons ni ne partageons de renseignements personnels, et nous ne les
utilisons pas pour de la publicité ciblée.</p>

<h2>Lecture de codes-barres</h2>
<p>Quand vous lisez un code-barres, l'application l'envoie à notre serveur, qui le
transmet à Open Food Facts et renvoie le résultat. Open Food Facts reçoit le
code-barres de notre serveur, jamais votre adresse ni votre appareil. Les
renseignements du produit sont gardés en cache sur notre serveur et rafraîchis
après 30 jours (un jour quand rien n'a été trouvé), classés par code-barres
seulement, jamais avec la personne qui a demandé. Quand Open Food Facts n'a pas
de réponse, notre serveur cherche dans les copies qu'il garde des produits
canadiens d'Open Food Facts et de USDA FoodData Central ; le code-barres ne va
nulle part ailleurs. Quand notre serveur est injoignable, l'application cherche
dans une copie gardée sur votre téléphone, et le code-barres ne le quitte pas.</p>
<p>Les renseignements sur les produits proviennent
d'<a href="https://world.openfoodfacts.org">Open Food Facts</a> sous la licence
<a href="https://opendatacommons.org/licenses/odbl/1-0/">Open Database License
(ODbL)</a> et, pour les produits vendus aux États-Unis, de
<a href="https://fdc.nal.usda.gov">USDA FoodData Central</a>, qui est du domaine
public. Le sous-ensemble que nous gardons en cache est offert sur demande sous
la même licence. Les allergènes sont déduits de la liste d'ingrédients imprimée
par notre propre catalogue, au moment de la lecture ; les étiquettes d'allergènes
d'une base de données sont traitées comme indicatives seulement, jamais comme la
réponse.</p>

<h2>Sur votre appareil</h2>
<p>Les profils, les recettes enregistrées, les notes, les produits lus et le
journal des premiers essais restent sur votre téléphone. Les notifications sont programmées sur le téléphone lui-même ; rien ne
nous est envoyé. Les sauvegardes de votre téléphone (iCloud ou un ordinateur)
peuvent inclure ces données sous votre compte Apple, comme le décrit la politique
d'Apple. Supprimer l'application les retire de l'appareil — nous n'avons aucune
copie à restaurer.</p>

<h2>Qui traite des données pour nous</h2>
<ul>
  <li><strong>Apple</strong> — Se connecter avec Apple, les achats et les
      abonnements, selon la politique de confidentialité d'Apple.</li>
  <li><strong>Railway</strong> — héberge notre serveur et son stockage.</li>
  <li><strong>Open Food Facts</strong> — reçoit de notre serveur les codes-barres
      lus, comme décrit plus haut.</li>
</ul>

<h2>Où les données sont conservées</h2>
<p>Votre compte, ses notes et ses sessions sont stockés sur des serveurs exploités
par Railway, qui peuvent se trouver à l'extérieur du Québec, notamment aux
États-Unis. Des renseignements conservés à l'extérieur du Québec peuvent être
soumis aux lois de cet endroit.</p>

<h2>Durée de conservation</h2>
<ul>
  <li>Compte et notes — jusqu'à la suppression du compte ; la suppression dans
      l'application les retire aussitôt.</li>
  <li>Sessions — une connexion dure 30 jours ; sa trace est effacée avec le
      compte.</li>
  <li>Cache de produits — rafraîchi après 30 jours, un jour pour un code-barres
      non trouvé ; il ne contient aucun renseignement personnel.</li>
  <li>Adresse IP — environ une minute, en mémoire.</li>
</ul>

<h2>Sécurité</h2>
<p>Les connexions sont chiffrées. Les jetons de session ne sont conservés que sous
forme de hachage, et les identifiants des notes sont brouillés. Si un incident
présente un risque de préjudice sérieux, nous en avisons les personnes concernées
et la Commission d'accès à l'information, comme la loi l'exige.</p>

<h2>Enfants</h2>
<p>Nummly s'adresse aux parents et aux personnes qui prennent soin d'enfants, pas
aux enfants. Elle ne vise pas les enfants de moins de 13 ans, et nous ne
recueillons pas sciemment de renseignements personnels à leur sujet. Les
renseignements sur un enfant qu'un parent saisit dans l'application restent sur
l'appareil de ce parent.</p>

<h2>Responsable de la protection des renseignements personnels</h2>
<p>En vertu de la Loi sur la protection des renseignements personnels dans le
secteur privé (Loi 25), la personne responsable de la protection des
renseignements personnels est ${OFFICER_FR}, joignable à
<a href="mailto:${CONTACT}">${CONTACT}</a>.</p>

<h2>Vos droits</h2>
<p>Vous pouvez demander à consulter les données liées à votre compte, à les
corriger, à les recevoir dans un format structuré et couramment utilisé, ou à les
faire supprimer. Réglages, Compte, Supprimer le compte les efface entièrement,
aussitôt ; vous pouvez aussi nous le demander. Vous pouvez retirer votre
consentement en tout temps en supprimant votre compte. Écrivez à
<a href="mailto:${CONTACT}">${CONTACT}</a> ; nous répondons dans les 30 jours. Au
Québec, vous pouvez aussi porter plainte auprès de la Commission d'accès à
l'information. Les résidents des États-Unis peuvent faire les mêmes demandes de
la même façon, quel que soit leur État.</p>

<h2>Modifications</h2>
<p>Si cette politique change, la date en haut de page change avec elle. Un
changement important est aussi annoncé dans les notes de mise à jour de
l'application sur l'App Store.</p>
`, "fr");

module.exports = { TERMS_EN, PRIVACY_EN, TERMS_FR, PRIVACY_FR };
