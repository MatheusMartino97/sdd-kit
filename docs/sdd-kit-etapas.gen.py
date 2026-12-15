css='''*{box-sizing:border-box;margin:0}body{font-family:"DejaVu Sans",sans-serif;color:#0f172a;background:#fff}
.wrap{width:1800px;padding:56px 64px}h1{font-size:46px;font-weight:800;letter-spacing:-.02em}
.sub{margin-top:10px;font-size:19px;color:#475569;max-width:1600px;line-height:1.45}
.router{display:flex;gap:28px;align-items:center;margin-top:24px;background:#111c44;color:#e2e8f0;border-radius:16px;padding:22px 28px}
.router code{font:700 27px "DejaVu Sans Mono",monospace;background:#2948d8;color:#fff;padding:12px 18px;border-radius:9px;white-space:nowrap}
.router p{font-size:17px;line-height:1.5;margin-bottom:10px}.tracks{display:flex;flex-wrap:wrap;gap:8px}
.tracks span{background:rgba(255,255,255,.1);border-radius:999px;padding:6px 13px;font-size:15px}.tracks b{color:#a5b4fc;margin-right:4px}
.legend{display:flex;gap:22px;margin:22px 0 4px;font-size:15px;color:#475569}.legend i{display:inline-block;width:11px;height:11px;border-radius:3px;margin-right:6px}
.sect{margin-top:30px;font-size:30px;font-weight:800}.sect span{font-size:16px;font-weight:500;color:#64748b;margin-left:10px}
table{width:100%;border-collapse:collapse;margin-top:10px}th{text-align:left;font-size:12.5px;letter-spacing:.08em;text-transform:uppercase;color:#64748b;padding:10px;border-bottom:2px solid #0f172a}
td{padding:13px 10px;border-bottom:1px solid #e2e8f0;vertical-align:top;font-size:16px;line-height:1.45}
td.n{font:800 21px "DejaVu Sans Mono",monospace;color:#1d4ed8;width:80px}td.n2{color:#0f766e}
td.st{font-weight:700;width:190px}td.st small{display:block;font-weight:400;color:#64748b;font-size:13.5px}
td.c{font:600 15px "DejaVu Sans Mono",monospace;color:#1e40af;width:250px}td.sk{width:520px}
.chips{display:flex;flex-wrap:wrap;gap:6px}.chip{font:600 14px "DejaVu Sans Mono",monospace;border:1.5px solid;border-radius:7px;padding:3px 8px}
.base{color:#7c3aed;background:#f5f3ff}.copy{color:#c2410c;background:#fff7ed}.inst{color:#047857;background:#ecfdf5}
.nat{color:#be185d;background:#fdf2f8}.kit{color:#1d4ed8;background:#eff6ff}.adp{color:#475569;background:#f8fafc}
.ddd{color:#0e7490;background:#ecfeff;border-style:dashed}.opt{opacity:.75;border-style:dashed}
.dd{color:#0e7490;font-weight:600;display:block;margin-top:4px}.foot{margin-top:24px;font-size:14.5px;color:#64748b;line-height:1.5}'''
m={'B':'base','C':'copy','I':'inst','N':'nat','K':'kit','A':'adp','D':'ddd'}
def chips(it): return '<div class="chips">'+''.join(f'<span class="chip {m[k[0]]}{" opt" if "?" in k else ""}">{t}</span>' for k,t in it)+'</div>'
def row(n,st,sub,cmd,it,how,dd='',cls='n'):
    d=f'<span class="dd">DDD: {dd}</span>' if dd else ''
    return f'<tr><td class="{cls}">{n}</td><td class="st">{st}<small>{sub}</small></td><td class="c">{cmd}</td><td class="sk">{chips(it)}</td><td>{how}{d}</td></tr>'
U=[('U1','Intake','pedido cru','/sdd-kit:intake',[('C','grilling'),('A','doc')],'Normaliza o pedido: origem, quem pediu, o que pediu, o que se sabe.'),
('U2','Triagem','tipo e escala','/sdd-kit:intake',[('A','search_cards'),('A','search_docs'),('D','ddd-glossary')],'Tipo, escala e duplicados. Bug e melhoria viram card direto. Usuário confirma com um clique.','encaixa no contexto (domain ≠ off)'),
('U3','Discovery','problema','/sdd-kit:discover',[('C','user-interview'),('C','research-synthesis'),('I?','last30days'),('D','ddd-eventstorming')],'Quem sofre, evidência proporcional à escala, por que agora, restrições.','EventStorming (domain: full)'),
('U4','Definição','PRD','/sdd-kit:shape',[('C','prd-writing'),('C','to-spec (modelo)'),('I?','marketing-psychology'),('D','ddd-strategic')],'PRD: apetite, solução, P0 ≤ 5, métrica e contramétrica, riscos. Posicionamento só em produto novo.','subdomínios, canvas, mapa (full); grava no repo só depois do go'),
('U5','Decisão','go, parked, killed','/sdd-kit:decide',[('K','prd-critic')],'Crítico independente ataca o PRD; o usuário decide com motivo.'),
('U6','Quebra','cards ready','/sdd-kit:breakdown',[('C','to-tickets'),('K','goldfish breakdown'),('A','create_card'),('A','link')],'Projeto → marcos → cards; feature → cards. Ligados ao doc nos dois lados.','corta nas fronteiras de contexto'),
('U7','Resultado','após released','/sdd-kit:outcome',[('A','doc + card')],'A métrica mexeu? Valor informado à mão na v1. Se não, o usuário decide voltar a U3.')]
D=[('2','Grooming','captured → ready','/sdd-kit:groom',[('C','grilling'),('K','ready-check + goldfish card'),('D','ddd-glossary')],'Card no template único: critérios com prova, done_when, decisões. Sai ready.','termos do card contra o glossário'),
('3','Planning','cadência','/sdd-kit:plan-cycle',[('A','list_cycle'),('A','assign')],'O que entra no ciclo, a ordem e o dono do card.'),
('3.1','Semana','cadência','/sdd-kit:week',[('I','frontend-design'),('I','hallmark'),('A','agenda'),('A','página')],'Distribui por dia nas horas livres, deixando 20% sem alocação.'),
('4','Desenho','standard, architecture','/sdd-kit:design',[('K','plan-check + goldfish plan'),('B','engineering-rfcs'),('D','ddd-aggregate')],'standard: plano curto aprovado de manhã, card vira planned. architecture: RFC + ADR com goldfish rfc.','agregados, só trabalho no core'),
('5','Execução','dono da branch','/sdd-kit:build',[('A','run-state + hooks'),('C','ponytail'),('C','tdd'),('B','root-cause + systematic-debugging'),('I','astryx (Meta)')],'Menor diff que resolve por inteiro (ponytail). Teste que falha primeiro, commits pequenos, gate verde. Com tela: astryx, frontend-design, hallmark.'),
('5→6','Antes do PR','dentro do build','/sdd-kit:build',[('C','verification-before-completion'),('N','/simplify'),('N','/security-review')],'Não diz "pronto" sem rodar o gate. Simplifica o diff e revisa segurança.'),
('6','PR','repete a cada push','/sdd-kit:pr',[('K','regras de texto'),('A','open_pr (rascunho)')],'Critério → evidência; "Como foi verificado" cita o SHA do head.'),
('7','Review','independente, só leitura','/sdd-kit:review',[('B','pr-review'),('C','silent-failure-hunter'),('C','pr-test-analyzer')],'Achados validados por revisor independente; escalação ao usuário.','nome fora do glossário, contexto cruzado sem ACL'),
('8','QA','has_ui: true','/sdd-kit:qa',[('B','qa'),('I?','agent-browser')],'Fluxos novos e de regressão; vídeo e relatório como evidência.'),
('9a','Entrega','teste','/sdd-kit:ship',[('A','merge'),('A','deploy'),('A','health · version')],'Usuário aprova o merge (sdd-kit:approved &lt;sha&gt;), deploy no ambiente de teste.'),
('10','Aceite','delivered → accepted','/sdd-kit:accept',[('A','comment')],'Evidência por critério; usuário ou dono do produto aceita.'),
('9b','Produção','sempre pergunta','/sdd-kit:ship --prod',[('A','deploy'),('A','health · version')],'Deploy em produção, saúde e versão; card released.'),
('11','Retro','cadência','/sdd-kit:retro',[('A','list_closed'),('K','ddd-model-review')],'Lições aprovadas e ajuste de limiares a partir dos eventos.','revisão do modelo de domínio'),
('I','Investigação','trilha','/sdd-kit:investigate',[('B','root-cause + systematic-debugging')],'Conhecimento com prazo (padrão 1 dia); reclassifica ou cancela o card.'),
('!','Incidente','trilha','/sdd-kit:incident',[('B','root-cause'),('B','postmortem')],'5 → 6 → 9b. Cria na hora o card do postmortem, o de prevenção e uma review pós-merge.')]
th='<tr><th>#</th><th>Etapa</th><th>Comando</th><th>Skills e adaptadores</th><th>Como é usada</th></tr>'
leg=[('#7c3aed','Base pessoal'),('#1d4ed8','Escrita pelo kit'),('#c2410c','Terceiro copiado'),('#047857','Terceiro instalado, versão fixa'),('#be185d','Nativo do Claude Code'),('#0e7490','DDD (domain ≠ off)'),('#475569','Adaptador')]
html=f'''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><style>{css}</style></head><body><div class="wrap">
<h1>sdd-kit · fluxo v2</h1>
<p class="sub">Upstream: do pedido cru a cards prontos, com PRD no Notion. Downstream: do card pronto à produção. Cada pedido percorre só o pedaço que precisa. O gate nunca é pulado; produção sempre pergunta.</p>
<div class="router"><code>/sdd-kit:intake</code><div><p>Recebe o pedido, classifica e roteia. O documento vive na ferramenta de documentos (Notion), nunca no tracker.</p>
<div class="tracks"><span><b>Bug</b> U1 · U2 → card</span><span><b>Melhoria</b> U1 · U2 → card</span><span><b>Feature</b> U1–U6</span><span><b>Projeto</b> U1–U6, com marcos</span><span><b>Produto novo</b> U1–U6, com validação</span><span><b>Nada</b> responde, liga ou arquiva</span></div></div></div>
<div class="router" style="background:#0b3b37;margin-top:12px"><code style="background:#0f766e">/sdd-kit:flow</code><div><p>Classifica o card por esforço × risco; área de risco eleva o mínimo para standard. O usuário confirma com um clique.</p>
<div class="tracks"><span><b>trivial</b> 5 · 6 · 9a · 9b</span><span><b>fix</b> 2 curto · 5 · 6 · 7 leve · 9a · 10 · 9b</span><span><b>standard</b> 2 · 4 · 5 · 6 · 7 · 8 · 9a · 10 · 9b</span><span><b>architecture</b> 2 · 4 RFC → breakdown</span><span><b>investigation</b> prazo → reclassifica</span><span><b>incident</b> 5 · 6 · 9b → postmortem</span></div></div></div>
<div class="legend">{''.join(f'<span><i style="background:{c}"></i>{t}</span>' for c,t in leg)}<span>tracejado = opcional</span></div>
<div class="sect">Upstream<span>pedido → card · estados do doc: intake, triaged, discovering, shaped, go, parked, killed, broken_down</span></div>
<table>{th}{''.join(row(*u) for u in U)}</table>
<div class="sect">Downstream<span>card → produção · estados do card: captured, ready, in_cycle, planned, in_progress, in_review, in_qa, delivered, accepted, released; blocked com motivo</span></div>
<table>{th}{''.join(row(*d,cls='n n2') if len(d)==7 else row(*d,'',cls='n n2') for d in D)}</table>
<p class="foot">Todas as skills de terceiros foram lidas na fonte, ou entram só depois de lidas. Fora da v1: unslop, teach e 21st (licença a verificar); loop-engineering, HyperFrames e hairline (depois do passo 10). Modelos do ddd-crew ficam em templates/ddd/ (CC-BY-SA); arquivos Apache mantêm a Apache; o resto é MIT. O DDD vem desligado por padrão.</p>
</div></body></html>'''
open('fluxo.html','w').write(html)
