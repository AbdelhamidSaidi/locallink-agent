const pptxgen=require('pptxgenjs');const fs=require('fs');
const src=fs.readFileSync('build_fr.js','utf8');
const pre=['Bonjour','Le Maroc','Voici','Comment','Un agent','Troisième','Pour finir'];
const NOTES=pre.map(p=>{const m=src.match(new RegExp('"('+p+'[^"]*)"'));return m?m[1]:''});
const IMG='/home/claude/deck/img/';
const INK='111111',GREEN='86BC25',GI='1E7A0B',MUTE='6B6B6B',PALE='F1F7E6',LINE='D9D9D9',W='FFFFFF',GREY='F4F4F4',MID='B9B9B9';
const F='Arial';
const pres=new pptxgen();pres.layout='LAYOUT_WIDE';pres.title='LocalLink Agent';pres.author='Abdelhamid Saidi';pres.lang='fr-FR';
pres.defineSlideMaster({title:'CONTENT',background:{color:W},slideNumber:{x:11.9,y:7.08,w:0.7,h:0.25,fontFace:F,fontSize:9,color:MUTE,align:'right'}});
pres.defineSlideMaster({title:'DARK',background:{color:INK}});
pres.addSection({title:'Pitch'});
const X=0.7,CW=11.93;

// ---------- NOTES AUTO-GUIDÉES ----------
const TIME=['0:00 → 0:55','0:55 → 1:45','1:45 → 2:35','4:50 → 5:40','5:40 → 6:30','6:30 → 7:20','7:20 → 8:10','8:10 → 9:00'];
const KEY=[
 ['Qui je suis : élève ingénieur data, FST Settat, 4 stages, seul sur le projet.','L’idée : une phrase d’acheteur → fournisseurs locaux notés sur 100 et expliqués.','Dans tous les secteurs, et rien n’est envoyé sans accord.'],
 ['69 193 coopératives, 98 % de TPME, 30 % des marchés publics réservés.','Aujourd’hui : habitués, annuaires à la main, vitrines.','Conclusion : l’offre existe mais reste introuvable.'],
 ['Une demande en mots simples → score sur 100 (capacité, adéquation, vérification, distance).','Règles fixes, pas l’IA : explicable. Poids au choix avec /poids (Dickson 1966, égaux, ou vos pourcentages).','Tous secteurs. Puis : LANCER LA DÉMO.'],
 ['5 étapes : demande, compréhension, recherche, score, validation.','Le modèle comprend ; des règles fixes notent ; l’humain approuve.','Seuls les fournisseurs inscrits sont cherchés ; tout est journalisé.'],
 ['Tout dans le Salesforce de l’acheteur, 5 étapes.','Étapes 1 à 3 opérationnelles (données de démo) ; 4 et 5 proposées.','Agentforce comprend et rédige, Apex score, Flow cherche.'],
 ['Consentement : seuls les inscrits, déclaration CNDP.','Contrôle humain : l’acheteur approuve tout.','Risque clé = biais contre les petits : règles fixes, audit proposé. Trust Layer.'],
 ['Réel : recherche opt-in, journal consenti, KPI par segment.','Aussi construit : lien WhatsApp pré-rempli (une personne tape Envoyer), poids au choix /poids.','Dire clairement ce qui est construit et ce qui ne l’est pas.'],
 ['Pas de financement : une introduction + une équipe Salesforce Deloitte.','En retour : go / no-go mesuré sur 4 indicateurs.','Phrase de fin : Trouver local. Sourcer de façon responsable. Inclure par conception.']];
const TRANS=['Je vous montre d’abord le problème.','Voyons ce que fait LocalLink : la démo.','Maintenant, passons à la démo.','Voyons où tout cela tourne : dans Salesforce.','Un agent qui contacte des fournisseurs doit être sûr.','Troisième thématique : le marketing automation.','Pour finir, ma demande.','Merci : place à vos questions.'];
const DEMO='\nDÉMO — ÉTAPES (écran Salesforce, aperçu de l’agent, version 15 active ; Telegram ouvert sur le téléphone du fournisseur)\n1. Passer à l’onglet Salesforce.\n2. Taper : 1000 gilets de sécurité imprimés, Casablanca, 3 semaines.\n3. Pendant l’attente : « L’IA lit la demande, ce sont des règles fixes qui notent. »\n4. Montrer le n°1 : coopérative de Salé, 98/100, avec raisons et risques.\n5. Montrer l’imprimerie : 85, « catégorie voisine, à confirmer ».\n6. Dire : « J’approuve le brouillon » ou « envoie le » → tâche enregistrée ; LocalLink envoie le message au fournisseur sur Telegram. Juste après : Make > scénario « Integration Salesforce, Telegram Bot » > Run once, puis montrer le message sur Telegram. Sur Telegram, répondre OUI (ou NON) : demander à l’agent « des réponses des fournisseurs ? » → il annonce « a dit oui », ou « a dit non, tu veux relancer ? ».\n7. Cas urgent : taper « URGENT : 500 sacs en tissu à Casablanca sous 48h, répartis la commande selon la capacité ». Montrer : capacité sur 48 h = capacité mensuelle × 2/30, arrondie vers le bas ; délai de livraison retiré du délai de la commande : jusqu’à 135 km même jour (durée entière), de 135 à 270 km J+1 (un jour de production en moins), au-delà de 270 km non contactés ; écart restant annoncé exactement ; petits fournisseurs gardés, données manquantes « à confirmer ».\n8. Une phrase : « Imprimerie, briques, transport : même agent. »\n9. Revenir aux diapositives (diapo 5).\nSI ÇA PLANTE OU > 20 s : continuer à parler du score et des règles.\nSI VOUS ÊTES EN RETARD : sauter les étapes 5 et 7.\n';
function guided(i,script){
 return 'REPÈRE TEMPS : '+TIME[i]+'\n\nSI VOUS OUBLIEZ, DITES CES 3 POINTS :\n'+KEY[i].map((k,j)=>(j+1)+'. '+k).join('\n')+'\n\nSCRIPT COMPLET :\n'+script+'\nPHRASE DE TRANSITION : '+TRANS[i]+'\n'+'\nSI VOUS ÊTES EN RETARD : couper la dernière phrase du script.';}
NOTES[2]=NOTES[2].replace(/Voici la solution\. À gauche.*?avec LocalLink : une seule demande, en mots simples\./,'Voici la solution. Une seule demande, en mots simples, comme sur cette diapositive.').replace('Les poids du score sont une hypothèse de départ, que le pilote devra régler.','Ces poids sont une hypothèse de départ. L’acheteur peut les changer avec la commande poids : poids Dickson 1966, poids égaux, ou ses propres pourcentages.').replace(' Ces poids sont une hypothèse de départ. L’acheteur peut les changer avec la commande poids : poids Dickson 1966, poids égaux, ou ses propres pourcentages.$','');
NOTES.splice(3,0,'Voyons comment ça marche, sans entrer dans la technique. Cinq étapes. Un : l’acheteur écrit sa demande avec ses propres mots. Deux : un modèle de langage, protégé par la couche de confiance de Salesforce, en extrait le produit, la quantité, la ville et le délai. Trois : l’agent interroge la base des fournisseurs inscrits, seulement ceux qui ont donné leur accord. Quatre : des règles fixes, écrites à l’avance, calculent la note sur 100 ; le modèle ne classe jamais. Cinq : l’acheteur relit et approuve, et chaque action est enregistrée. Le modèle comprend, les règles décident, l’humain valide.');
for(let i=0;i<8;i++){NOTES[i]=NOTES[i].replace(/pilote de huit semaines/g,'pilote').replace(/de 8 semaines/g,'').replace(/huit semaines/g,'');NOTES[i]=guided(i,NOTES[i]);}
const QA='QUESTIONS PROBABLES (réponses courtes ; détails en annexe)\n- Peut-on changer les poids ? Oui : commande /poids (poids Dickson 1966, poids égaux, ou vos pourcentages), construite et testée, hors démo. Limite : étude de 1966, acheteurs nord-américains.\n- Qui paie ? L’entreprise acheteuse, déjà sur Agentforce. Les fournisseurs ne paient jamais (annexe 15).\n- Pourquoi faire confiance au score ? Règles fixes, raisons et risques affichés ; poids = hypothèse à régler avec de vrais acheteurs ; payer ne change jamais un score.\n- Y a-t-il un client ? Non, pas encore : c’est un prototype de hackathon ; prochaine étape, un pilote sur une catégorie et une région, avec go / no-go mesuré.\n- Données réelles ? Non, fictives, comme exigé. Le pipeline de 30 000 profils reste chez Maamora (annexe 13).\n- Et si ODCO ajoute les devis ? Réponse : rapidité, partenaires Salesforce, flux de travail de l’acheteur (annexe 16).\n- Qu’est-ce qui est vraiment construit ? Recherche opt-in, score, brouillon, approbation enregistrée en tâche puis message envoyé au fournisseur sur Telegram, réponse OUI/NON du fournisseur remontée à l’acheteur (si NON, l’agent propose de relancer un autre fournisseur), compte fournisseur sur Telegram (/inscription, /profil, /modifier, /supprimer, /help), mode urgence, KPI, poids au choix (/poids). Le reste n’est pas construit.\n- Taille du marché ? À mesurer par le bas : entreprises sur Salesforce × demandes par mois × valeur (annexe 14).\n- Et en urgence (500 unités, 48 h) ? Capacité sur 48 h = capacité mensuelle × 2/30, arrondie vers le bas ; commande répartie entre les petits fournisseurs selon leur capacité, après retrait du délai de livraison (jusqu’à 135 km : même jour ; 135 à 270 km : J+1 ; au-delà : non contactés) ; données manquantes marquées « à confirmer », jamais exclues ; si un fournisseur refuse, sa part passe aux autres puis aux suivants ; écart restant annoncé exactement.\n- Pourquoi 135 et 270 km ? Code de la route marocain : 4 h 30 de conduite continue au maximum et 9 h par jour ; à 60 km/h de moyenne (vitesse minimale du code), cela donne 270 km et 540 km ; je divise par 2 pour garder une marge de sécurité : 135 km (même jour) et 270 km (J+1). Source : maroctl.com.\n- Comment un fournisseur s’inscrit-il ? Par Telegram, commande /inscription : questions une par une, dont une remarque d’inclusion (dirigée par des femmes, personnes en situation de handicap, ou « - » si aucune), puis consentement OUI ; le compte est créé dans Salesforce et la remarque apparaît dans les détails du compte comme un plus. Il peut ensuite voir, modifier ou supprimer son profil.\nÀ ÉVITER : « prouvé », « en production », « vérifié par Deloitte ».';
const ANN={
 'Annexe · Pourquoi ce projet':'À DIRE : 30 000 profils collectés chez Maamora, les données y restent, j’apporte la méthode. Les trois thématiques répondent au même problème.',
 'Annexe · Mon rôle, en solo':'À DIRE : seul sur le projet, j’ai porté les 5 étapes. Objectif : stage de fin d’études, relier technique et impact métier.',
 'Annexe · Preuves à ce jour':'À DIRE : fait = pipeline 30 000 profils + prototype suplink (~160 fournisseurs d’exemple). Démo = version 12. Pas encore de client payant.',
 'Annexe · Marché':'À DIRE : l’offre est sourcée ; la demande est à mesurer (entreprises sur Salesforce × demandes par mois × valeur). Règle d’arrêt : moins de 10 demandes par mois et par acheteur.',
 'Annexe · Modèle économique':'À DIRE : l’acheteur paie, les fournisseurs jamais. Coût d’usage 0,50 à 1,00 $ par demande (estimation). Quatre objectifs go / no-go, aucun résultat revendiqué.',
 'Annexe · Concurrence':'À DIRE : les suites achats connaissent vos fournisseurs ; les annuaires listent tout le monde ; LocalLink fait les deux, avec consentement. Menace : ODCO ajoute les devis.',
 'Annexe · Feuille de route et risques':'À DIRE : quatre risques, chacun une mesure. 4 déc. démo ; avant le pilote 5 entretiens ; T1 2027 pilote.'};
const credits={cover:'Ekaterina Kvelidze, CC BY-SA 4.0',problem:'Dan Lundberg, CC BY-SA 2.0',solution:'AdilElouarti, CC0',salesforce:'Christopher Bowns, CC BY-SA 2.0',rai:'Orlysi, CC BY-SA 4.0',marketing:'USFWS, domaine public',experience:'Ekaterina Kvelidze, CC BY-SA 4.0',about:'Tirza van Dijk, CC0',role:'Jadcooper, CC BY-SA 4.0',feasibility:'Luis Gomes, CC0',users:'Viault, CC BY-SA 3.0',value:'elchicogris, CC BY-SA 2.0',next:'Levente32, domaine public','meknes-market':'Ekaterina Kvelidze, CC BY-SA 4.0','fez':'Mike Prince, CC BY 2.0'};
function imgPath(n){return n==='meknes-market'?IMG+'meknes-market.jpg':n==='fez'?IMG+'fez-pottery.jpg':IMG+'h/'+n+'.jpg';}
function T(s,t,o){s.addText(t,Object.assign({fontFace:F,margin:0,isTextBox:true,valign:'top'},o));}
function circlePhoto(s,photo,x,y,d,creditColor){
 s.addShape(pres.ShapeType.ellipse,{x:x-0.08,y:y-0.08,w:d+0.16,h:d+0.16,fill:{color:GREEN},line:{color:GREEN}});
 s.addImage({path:imgPath(photo),x,y,w:d,h:d,rounding:true,altText:'Photo illustrative'});
 T(s,'Photo : '+credits[photo],{x:x-1.2,y:y+d+0.14,w:d+1.2,h:0.2,fontSize:7,color:creditColor||MUTE,align:'right'});}
function banner(s,photo){
 photo=({about:'cover',feasibility:'experience'})[photo]||photo;
 s.addShape(pres.ShapeType.rect,{x:8.45,y:0.3,w:4.18,h:1.73,fill:{color:GREEN},line:{color:GREEN}});
 s.addImage({path:'/home/claude/deck/img/b/'+(photo==='meknes-market'?'problem':photo==='fez'?'solution':photo)+'.jpg',x:8.5,y:0.35,w:4.08,h:1.63,altText:'Photo illustrative'});
 T(s,'Photo : '+credits[photo],{x:8.5,y:2.06,w:4.08,h:0.2,fontSize:8,color:MUTE,align:'right'});}
function base(kick,title,photo,foot,notes,sec,bg){
 const s=pres.addSlide({masterName:'CONTENT',sectionTitle:sec});
 if(bg)bg(s);
 banner(s,photo);
 T(s,kick.toUpperCase(),{x:X,y:0.5,w:7.6,h:0.3,fontSize:11,bold:true,color:bg?INK:GI,charSpacing:3});
 T(s,[{text:title,options:{bold:true,color:INK}},{text:'.',options:{bold:true,color:bg?W:GREEN}}],{x:X,y:0.88,w:7.6,h:1.1,fontSize:28});
 if(!bg)s.addShape(pres.ShapeType.rect,{x:X,y:1.95,w:0.9,h:0.06,fill:{color:GREEN},line:{color:GREEN}});
 if(foot)T(s,foot,{x:X,y:6.62,w:11.3,h:0.42,fontSize:10.5,color:MUTE});
 T(s,'LocalLink Agent · Hackathon Stagiaires FY27',{x:X,y:7.08,w:5,h:0.25,fontSize:9,color:MUTE});
 if(!notes&&ANN[kick])notes=ANN[kick];
 if(notes)s.addNotes(notes);
 return s;}
function rule(s,y){s.addShape(pres.ShapeType.line,{x:X,y,w:CW,h:0,line:{color:LINE,width:0.75}});}
function band(s,y,lab,text,h=0.8){s.addShape(pres.ShapeType.rect,{x:X,y,w:CW,h,fill:{color:INK},line:{color:INK}});
 T(s,lab.toUpperCase(),{x:X+0.3,y,w:2.0,h,fontSize:9,bold:true,color:GREEN,charSpacing:2,valign:'middle'});
 T(s,text,{x:X+2.4,y,w:CW-2.7,h,fontSize:14,color:W,valign:'middle'});}
function pill(s,x,y,w,t,on){s.addShape(pres.ShapeType.roundRect,{x,y,w,h:0.3,fill:{color:on?GREEN:W},line:{color:on?GREEN:'AAAAAA',width:1},rectRadius:0.15});
 T(s,t,{x,y,w,h:0.3,fontSize:8,bold:true,color:on?INK:MUTE,align:'center',valign:'middle',charSpacing:1});}
function table(s,y,rows,cw,fs=13){const r=rows.map((row,i)=>row.map(c=>({text:c,options:{bold:i===0,color:i===0?W:INK,fill:{color:i===0?INK:W},fontFace:F,fontSize:fs,border:[{type:'none'},{type:'none'},{type:'solid',pt:0.75,color:LINE},{type:'none'}],valign:'middle'}})));
 s.addTable(r,{x:X,y,w:CW,colW:cw,margin:[0.08,0.12,0.08,0.12]});}
function statRow(s,y,h,stat,lab,text,dark){
 if(dark)s.addShape(pres.ShapeType.rect,{x:X,y,w:CW,h,fill:{color:INK},line:{color:INK}});
 T(s,stat,{x:X+0.25,y,w:3.0,h,fontSize:38,bold:true,color:dark?GREEN:GI,valign:'middle'});
 if(lab)T(s,lab.toUpperCase(),{x:X+3.5,y:y+0.16,w:CW-3.8,h:0.25,fontSize:9,bold:true,color:dark?GREEN:GI,charSpacing:2});
 T(s,text,{x:X+3.5,y:y+(lab?0.45:0.1),w:CW-3.8,h:h-(lab?0.55:0.2),fontSize:15,color:dark?W:INK,valign:lab?'top':'middle'});
 if(!dark)rule(s,y+h);}
function stepRows(s,y0,rows,rh){rows.forEach((r,i)=>{const y=y0+i*rh;
 s.addShape(pres.ShapeType.ellipse,{x:X,y:y+(rh-0.5)/2,w:0.5,h:0.5,fill:{color:r.hot?GREEN:INK},line:{color:r.hot?GREEN:INK}});
 T(s,r.n,{x:X,y:y+(rh-0.5)/2,w:0.5,h:0.5,fontSize:12,bold:true,color:r.hot?INK:W,align:'center',valign:'middle'});
 T(s,r.t,{x:X+0.8,y,w:2.4,h:rh,fontSize:17,bold:true,color:INK,valign:'middle'});
 T(s,r.d,{x:X+3.3,y,w:8,h:rh,fontSize:14,color:INK,valign:'middle'});
 rule(s,y+rh);});}


const QA2=QA.replace(/ \(annexe \d+\)/g,'').replace('détails en annexe','détails à la demande');
NOTES[0]='REPÈRE TEMPS : 0:00 → 0:15\n\nSCRIPT : Bonjour, je m’appelle Abdelhamid Saidi, élève ingénieur data à la FST de Settat, avec quatre stages en données, et je participe en solo. Mon projet s’appelle LocalLink Agent : un acheteur écrit son besoin en une phrase, l’agent rend des fournisseurs locaux notés sur cent et expliqués, et rien n’est envoyé sans accord. Je commence par le problème.';
NOTES[1]='REPÈRE TEMPS : 0:15 → 0:55\n\nSI VOUS OUBLIEZ : 69 193 coopératives · 98 % TPME · 30 % des marchés publics réservés → l’offre existe mais reste introuvable.\n\nSCRIPT : Le Maroc compte soixante-neuf mille cent quatre-vingt-treize coopératives, et plus de quatre-vingt-dix-huit pour cent des entreprises sont des TPME. Les marchés publics réservent trente pour cent de leurs achats prévus à ces acteurs. Pourtant, un acheteur appelle ses habituels, ou trie à la main des annuaires comme Kerix ou B2BMap, ou regarde des vitrines comme ODCO qui ne répondent pas à son besoin précis. L’offre locale existe, mais elle reste introuvable.';
NOTES[2]='REPÈRE TEMPS : 0:55 → 1:30\n\nSI VOUS OUBLIEZ : une phrase → score sur 100 (capacité, adéquation, vérification, distance) · règles fixes, pas l’IA · poids au choix (/poids).\n\nSCRIPT : Voici la solution. L’acheteur écrit sa demande en mots simples. L’agent la comprend, puis note chaque fournisseur sur cent : capacité à livrer dans le délai, adéquation de la catégorie, niveau de vérification, distance. Ce n’est pas l’IA qui classe, ce sont des règles fixes : chaque rang est explicable, et payer ne change jamais un score. L’acheteur peut régler les poids avec la commande poids. C’est valable pour tous les secteurs.\n\nTRANSITION : Voyons le parcours, de la demande à la décision.';
NOTES[3]='REPÈRE TEMPS : 1:30 → 2:00\n\nSI VOUS OUBLIEZ : 5 étapes · le modèle comprend, les règles décident, l’humain valide · seuls les inscrits consentants, rien ne part avant l’approbation.\n\nSCRIPT : Cinq étapes. L’acheteur écrit sa demande ; un modèle en extrait produit, quantité, ville et délai ; seuls les fournisseurs inscrits et consentants sont cherchés ; des règles fixes notent ; l’acheteur approuve, et le message part alors sur Telegram. Le modèle comprend, les règles décident, l’humain valide.\n\nTRANSITION : Maintenant, passons à la démo.';

// ===== 1 Cover
let s=pres.addSlide({masterName:'DARK',sectionTitle:'Pitch'});
s.addShape(pres.ShapeType.ellipse,{x:6.9,y:-1.4,w:9.2,h:9.2,fill:{color:GREEN},line:{color:GREEN}});
s.addShape(pres.ShapeType.ellipse,{x:8.2,y:-0.3,w:7.0,h:7.0,fill:{color:'6FA11A'},line:{color:'6FA11A'}});
s.addImage({path:IMG+'h/cover.jpg',x:8.35,y:0.95,w:4.7,h:4.7,rounding:true,altText:'Photo illustrative'});
s.addShape(pres.ShapeType.ellipse,{x:8.35,y:0.95,w:4.7,h:4.7,fill:{color:W,transparency:100},line:{color:W,width:3}});
T(s,'HACKATHON STAGIAIRES FY27',{x:0.8,y:1.3,w:7,h:0.35,fontSize:13,bold:true,color:GREEN,charSpacing:4});
T(s,[{text:'LocalLink',options:{breakLine:true,color:W}},{text:'Agent',options:{color:W}},{text:'.',options:{color:GREEN}}],{x:0.8,y:1.9,w:7,h:2.6,fontSize:70,bold:true});
s.addShape(pres.ShapeType.rect,{x:0.8,y:6.0,w:0.9,h:0.06,fill:{color:GREEN},line:{color:GREEN}});
T(s,[{text:'Abdelhamid Saidi',options:{bold:true,color:GREEN}},{text:'   Élève ingénieur · FST Settat',options:{color:W}}],{x:0.8,y:6.25,w:7,h:0.4,fontSize:14});
T(s,'Photo : '+credits.cover,{x:8.0,y:7.1,w:5.2,h:0.25,fontSize:8,color:'CCCCCC',align:'right'});
s.addNotes(NOTES[0]);

// ===== 2 Problème : trois cartes stat
s=base('Problème','L’offre locale existe, mais reste introuvable','problem','Sources : ODCO via Hespress (juil. 2026) · Maroc PME via La Vie Éco (nov. 2026) · Décret n° 2-22-431, art. 148',NOTES[1],'Pitch');
[['69 193','coopératives au Maroc, dans 24 secteurs'],['98 %+','des entreprises marocaines sont des TPME : très petites, petites ou moyennes'],['30 %','des marchés publics prévus réservés aux TPME, coopératives et auto-entrepreneurs']].forEach((c,i)=>{const x=X+i*4.05;
 s.addShape(pres.ShapeType.rect,{x,y:2.45,w:3.83,h:2.5,fill:{color:GREY},line:{color:GREY}});
 s.addShape(pres.ShapeType.rect,{x,y:2.45,w:3.83,h:0.08,fill:{color:GREEN},line:{color:GREEN}});
 T(s,c[0],{x:x+0.3,y:2.75,w:3.3,h:1.0,fontSize:50,bold:true,color:GI});
 T(s,c[1],{x:x+0.3,y:3.85,w:3.25,h:1.0,fontSize:16,color:INK});});
band(s,5.3,'Aujourd’hui','Fournisseurs habituels, annuaires à trier à la main, vitrines sans lien avec la demande : l’acheteur ne trouve pas.',1.0);

// ===== 3 Solution : bulle + classement + donut du score
s=base('Solution','Une phrase devient un classement noté et expliqué','solution','Données de démo fictives. Poids au choix : commande /poids (Dickson 1966, égaux ou vos pourcentages).',NOTES[2],'Pitch');
s.addShape(pres.ShapeType.roundRect,{x:X,y:2.4,w:7.3,h:0.9,fill:{color:INK},line:{color:INK},rectRadius:0.12});
T(s,'L’ACHETEUR DEMANDE',{x:X+0.25,y:2.5,w:3,h:0.25,fontSize:8,bold:true,color:GREEN,charSpacing:2});
T(s,'« 1000 gilets de sécurité imprimés, Casablanca, 3 semaines »',{x:X+0.25,y:2.78,w:6.9,h:0.4,fontSize:16,color:W,bold:true});
T(s,'CLASSEMENT SUR 100 · RAISONS ET RISQUES AFFICHÉS',{x:X,y:3.55,w:7.3,h:0.25,fontSize:9,bold:true,color:GI,charSpacing:2});
[['Coopérative Couture Solidaire · Salé','capacité suffisante · dirigée par des femmes',98,1],['Imprimerie Atlas Print · Casablanca','catégorie voisine : à confirmer',85,1],['Maroquinerie Bab Ftouh · capacité partielle','risques signalés',54,0]].forEach((r,i)=>{const y=3.9+i*0.72;
 T(s,r[0],{x:X,y,w:4.0,h:0.3,fontSize:13,bold:true,color:INK});T(s,r[1],{x:X,y:y+0.3,w:4.0,h:0.25,fontSize:12,color:MUTE});
 s.addShape(pres.ShapeType.rect,{x:4.9,y:y+0.17,w:1.9,h:0.16,fill:{color:'E6E6E6'},line:{color:'E6E6E6'}});
 s.addShape(pres.ShapeType.rect,{x:4.9,y:y+0.17,w:1.9*r[2]/100,h:0.16,fill:{color:r[3]?GREEN:'AAAAAA'},line:{color:r[3]?GREEN:'AAAAAA'}});
 T(s,String(r[2]),{x:6.9,y:y+0.05,w:0.8,h:0.4,fontSize:20,bold:true,color:r[3]?GI:MUTE,align:'right'});});
// donut des poids
T(s,'COMMENT LE SCORE EST CALCULÉ',{x:8.5,y:2.4,w:4.1,h:0.25,fontSize:9,bold:true,color:GI,charSpacing:2});
s.addChart(pres.charts.DOUGHNUT,[{name:'Poids',labels:['Capacité','Adéquation','Vérification','Distance'],values:[35,30,20,15]}],{x:8.5,y:2.7,w:2.2,h:2.2,holeSize:55,chartColors:[GREEN,INK,'5C8A1A',MID],showLegend:false,showLabel:false,showValue:false,showPercent:false,dataBorder:{pt:2,color:'FFFFFF'}});
T(s,'100',{x:8.5,y:3.55,w:2.2,h:0.5,fontSize:22,bold:true,color:INK,align:'center',valign:'middle'});
[['Capacité',35,GREEN],['Adéquation',30,INK],['Vérification',20,'5C8A1A'],['Distance',15,MID]].forEach((l,i)=>{const y=3.0+i*0.42;
 s.addShape(pres.ShapeType.rect,{x:10.95,y:y+0.06,w:0.16,h:0.16,fill:{color:l[2]},line:{color:l[2]}});
 T(s,l[0]+'  '+l[1]+' %',{x:11.2,y,w:1.6,h:0.3,fontSize:13,color:INK,valign:'middle'});});
T(s,'Règles fixes, pas le modèle. Payer ne change jamais un score.',{x:8.5,y:5.0,w:4.1,h:0.6,fontSize:13,color:MUTE});
band(s,5.85,'Tous secteurs','Imprimerie, construction, alimentaire, transport, services : même demande, même score.',0.58);

// ===== 4 Comment ça marche : pipeline en 5 étapes
s=base('Le parcours','Du besoin à la décision, en cinq étapes','next','Vue simplifiée. Le modèle ne fait que comprendre la demande : le classement vient de règles fixes.',NOTES[3],'Pitch');
const pipe=[['Demande','L’acheteur écrit son besoin avec ses mots','ACHETEUR',INK],['Compréhension','Un modèle d’IA en extrait produit, quantité, ville, délai','IA',GREEN],['Recherche','Seuls les fournisseurs inscrits et consentants sont cherchés','DONNÉES',INK],['Score','Des règles fixes notent chaque fournisseur sur 100','RÈGLES',GREEN],['Validation','L’acheteur approuve ; le message part sur Telegram','HUMAIN',INK]];
pipe.forEach((p,i)=>{const x=X+i*2.43;const g=p[3]===GREEN;
 s.addShape(pres.ShapeType.chevron,{x,y:2.4,w:2.3,h:0.85,fill:{color:p[3]},line:{color:p[3]}});
 T(s,'0'+(i+1),{x:x+0.4,y:2.4,w:1.4,h:0.85,fontSize:24,bold:true,color:g?INK:W,valign:'middle',align:'center'});
 s.addShape(pres.ShapeType.rect,{x:x+0.05,y:3.5,w:2.2,h:2.0,fill:{color:GREY},line:{color:GREY}});
 T(s,p[0],{x:x+0.2,y:3.62,w:1.9,h:0.4,fontSize:16,bold:true,color:INK});
 T(s,p[1],{x:x+0.2,y:4.1,w:1.9,h:1.3,fontSize:14,color:INK});
 pill(s,x+0.3,5.7,1.7,p[2],g);});
band(s,6.08,'En une phrase','Le modèle comprend, les règles décident, l’humain valide. Rien ne part sans l’accord de l’acheteur.',0.46);

// ===== DÉMO : diapositive d'ancrage
s=pres.addSlide({masterName:'DARK',sectionTitle:'Pitch'});
s.addShape(pres.ShapeType.ellipse,{x:7.6,y:-1.6,w:8.6,h:8.6,fill:{color:GREEN},line:{color:GREEN}});
s.addShape(pres.ShapeType.ellipse,{x:8.9,y:-0.5,w:6.4,h:6.4,fill:{color:'6FA11A'},line:{color:'6FA11A'}});
T(s,'DÉMO EN DIRECT',{x:0.8,y:1.1,w:7,h:0.4,fontSize:14,bold:true,color:GREEN,charSpacing:5});
T(s,[{text:'Maintenant, passons',options:{breakLine:true,color:W}},{text:'à la démo',options:{color:W}},{text:'.',options:{color:GREEN}}],{x:0.8,y:1.7,w:8.2,h:2.4,fontSize:58,bold:true});
s.addShape(pres.ShapeType.rect,{x:0.8,y:4.35,w:0.9,h:0.06,fill:{color:GREEN},line:{color:GREEN}});
s.addShape(pres.ShapeType.roundRect,{x:0.8,y:4.7,w:8.4,h:0.95,fill:{color:'222222'},line:{color:GREEN,width:1.5},rectRadius:0.12});
T(s,'L’ACHETEUR ÉCRIT',{x:1.05,y:4.8,w:4,h:0.25,fontSize:9,bold:true,color:GREEN,charSpacing:2});
T(s,'« 1000 gilets de sécurité imprimés, Casablanca, 3 semaines »',{x:1.05,y:5.1,w:8.0,h:0.45,fontSize:17,bold:true,color:W});
T(s,'Une phrase  →  un classement noté  →  un brouillon approuvé  →  Telegram',{x:0.8,y:6.1,w:9,h:0.4,fontSize:15,color:'CCCCCC'});
T(s,'Données de démo fictives',{x:0.8,y:7.0,w:5,h:0.25,fontSize:9,color:'999999'});
s.addImage({path:'/mnt/user-data/uploads/9a6aba98-image.png',x:10.1,y:1.45,w:2.2,h:1.54,altText:'Logo Salesforce'});
s.addImage({path:'/mnt/user-data/uploads/99fa705c-image.png',x:10.55,y:3.35,w:1.3,h:1.3,altText:'Logo Telegram'});
s.addNotes('REPÈRE TEMPS : 2:00 → 6:00 (démo, 4 min)\n\nDIRE : Maintenant, passons à la démo.\n\n'+DEMO+'\nPHRASE DE TRANSITION (après la démo) : Pour conclure : gains, ce qui est construit et suite.');


// ===== 5 Impact & suite
s=base('Impact & suite','Gains à mesurer, ce qui est construit, suite concrète','experience','Données de démo fictives. Objectifs à convenir avec l’acheteur pilote.','REPÈRE TEMPS : 6:00 → 7:00 (puis questions du jury 7:00 → 9:00)\n\nSI VOUS OUBLIEZ : gains = objectifs de pilote · construit = recherche, score, envoi Telegram après approbation, réponse OUI/NON remontée à l’acheteur, compte fournisseur géré sur Telegram, mode urgence · suite = IA côté fournisseur (réponses libres en darija, français, arabe) puis pilote ; demande = une introduction + une équipe Salesforce.\n\nSCRIPT : Pour conclure. Les gains sont des objectifs à mesurer pendant un pilote : présélection en moitié moins de temps, trente pour cent des demandes qui atteignent une coopérative ou une TPME, moins de cinq pour cent de désinscriptions. Ce qui est construit aujourd’hui, c’est la recherche, le score avec poids au choix, l’envoi du message au fournisseur sur Telegram après approbation, sa réponse oui ou non remontée à l’acheteur dans Salesforce, un compte fournisseur entièrement géré sur Telegram — inscription, consultation, modification, suppression — avec une remarque d’inclusion, par exemple dirigée par des femmes ou employant des personnes en situation de handicap, et un mode urgence qui répartit une commande entre les petits fournisseurs proches, avec des capacités calculées exactement. La suite : étendre l’IA côté fournisseur, pour comprendre ses réponses libres en darija, en français ou en arabe, sans commandes ; puis un pilote sur une catégorie et une région. Ma demande : pas de financement, une introduction à un client Salesforce et une équipe Salesforce de Deloitte pour co-piloter ce pilote. Trouver local. Sourcer de façon responsable. Inclure par conception. Merci, je suis prêt pour vos questions.\n\nÀ ÉVITER : « prouvé », « en production », « vérifié par Deloitte ».\n\n'+QA2,'Pitch');
[['GAINS À MESURER',['Présélection en moitié moins de temps','30 %+ des demandes atteignent une coopérative ou TPME','Désinscriptions sous 5 %']],['CONSTRUIT AUJOURD’HUI',['Recherche : fournisseurs consentants','Score sur 100, règles fixes','Envoi Telegram, OUI / NON remonté','Compte fournisseur Telegram : remarque inclusion, /profil, /modifier, /supprimer','Mode urgence réparti']],['SUITE',['IA côté fournisseur : réponses libres comprises (darija, français, arabe)','Pilote : 1 catégorie, 1 région, 20+ demandes réelles','Go / no-go mesuré']]].forEach((c,i)=>{const x=X+i*4.05;
 s.addShape(pres.ShapeType.rect,{x,y:2.4,w:3.83,h:3.05,fill:{color:GREY},line:{color:GREY}});
 s.addShape(pres.ShapeType.rect,{x,y:2.4,w:3.83,h:0.08,fill:{color:GREEN},line:{color:GREEN}});
 T(s,c[0],{x:x+0.3,y:2.65,w:3.3,h:0.3,fontSize:12,bold:true,color:GI,charSpacing:2});
 T(s,c[1].map((t,j)=>({text:t,options:{bullet:true,breakLine:j<c[1].length-1,paraSpaceAfter:5}})),{x:x+0.3,y:3.0,w:3.4,h:2.4,fontSize:12,color:INK});});
band(s,5.65,'Ma demande','Pas de financement : une introduction à un client Salesforce + une équipe Salesforce pour co-piloter le pilote.',0.8);

// ===== Merci
s=pres.addSlide({masterName:'DARK',sectionTitle:'Pitch'});
s.addShape(pres.ShapeType.ellipse,{x:7.6,y:-1.6,w:8.6,h:8.6,fill:{color:GREEN},line:{color:GREEN}});
s.addShape(pres.ShapeType.ellipse,{x:8.9,y:-0.5,w:6.4,h:6.4,fill:{color:'6FA11A'},line:{color:'6FA11A'}});
T(s,[{text:'Merci pour',options:{breakLine:true,color:W}},{text:'votre attention',options:{color:W}},{text:'.',options:{color:GREEN}}],{x:0.8,y:2.2,w:8.6,h:2.6,fontSize:60,bold:true});
s.addShape(pres.ShapeType.rect,{x:0.8,y:5.0,w:0.9,h:0.06,fill:{color:GREEN},line:{color:GREEN}});
s.addNotes('Merci pour votre attention. Je suis prêt pour vos questions.');
pres.writeFile({fileName:'/home/claude/pptx_build/LocalLink_Agent_finale_FR_v11.pptx'}).then(()=>console.log('ok'));