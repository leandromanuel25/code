# Code One By One — plataforma gratuita

## Arquitectura
- Frontend: Vite + JavaScript (publicável como site estático na Vercel).
- Backend: Supabase Auth + PostgreSQL + funções SQL (RPC).
- Isolamento: `company_id` em cada registo empresarial e políticas Row Level Security (RLS).
- Documentos: numeração sequencial transaccional por empresa, tipo, série e ano.
- Preço: gratuito para todos; esta versão não inclui pagamentos nem subscrições.

## 1. Criar a base Supabase
1. Cria um projecto em https://supabase.com/.
2. Abre SQL Editor.
3. Executa todo o conteúdo de `supabase/schema.sql`.
4. Em Authentication > URL Configuration, define o Site URL para o endereço da Vercel e adiciona também `http://localhost:5173` em Redirect URLs.
5. Em Authentication > Providers > Email, mantém confirmação de email activada para utilização pública. Configura SMTP próprio antes de abrir ao público, para evitar limites do serviço de email de teste.

## 2. Configurar localmente
1. Instala Node.js LTS.
2. Extrai o ZIP e abre a pasta no terminal.
3. Executa `npm install`.
4. Copia `.env.example` para `.env`.
5. No Supabase, abre Project Settings > API e copia Project URL e anon/public key para `.env`.
6. Executa `npm run dev` e abre o endereço local mostrado no terminal.

Nunca coloques a `service_role` key no frontend, no GitHub ou na Vercel. Só a anon/public key deve ser usada no browser; RLS é obrigatória.

## 3. Publicar na Vercel
1. Envia o projecto para um repositório GitHub.
2. Na Vercel, importa esse repositório.
3. Framework Preset: Vite. Build command: `npm run build`. Output directory: `dist`.
4. Em Project Settings > Environment Variables, adiciona:
   - `VITE_SUPABASE_URL` = Project URL do Supabase
   - `VITE_SUPABASE_ANON_KEY` = anon/public key do Supabase
5. Faz Deploy.
6. Adiciona o domínio Vercel nas Redirect URLs do Supabase e testa o registo, confirmação de email, login e logout.

## 4. Fluxo do utilizador
1. Visitante cria conta com email e palavra-passe.
2. Confirma o email, se a confirmação estiver activa.
3. Na primeira entrada, regista a empresa/actividade e NIF.
4. A aplicação abre a área privada da empresa.
5. Regista clientes e produtos/serviços.
6. Cria facturas com linhas, quantidades e IVA configurável por artigo.
7. Consulta a factura e usa Imprimir > Guardar como PDF no navegador.

## 5. Modelo de acesso
A plataforma é gratuita para todos. Não há cobrança, plano premium ou gateway de pagamento nesta versão. "Gratuito" não significa capacidade técnica infinita: antes de divulgar amplamente, define limites anti-abuso, quotas de armazenamento/email e monitorização do consumo Supabase/Vercel, sem cobrar aos utilizadores.

## 6. Estado e limites desta entrega
Implementado no MVP: registo/login, criação da primeira empresa, dados empresariais isolados por RLS, clientes, produtos, despesas, criação de factura por RPC com sequência concorrente segura, IVA por linha, impressão/guardar PDF pelo browser, resumo e definições.
Ainda por implementar antes de produção pública: convites e múltiplos membros por empresa; múltiplas empresas por utilizador e selector; edição/eliminação segura de documentos; pagamentos/recibos/notas de crédito; relatórios fiscais completos; painel administrativo global com ferramentas de suporte; recuperação de palavra-passe e ecrãs de confirmação de email personalizados; testes automatizados, backup/monitorização e revisão de segurança independente.
A área AGT não está integrada nem certificada. O número FT A/ano é sequência interna de demonstração, não garante cumprimento de regras fiscais angolanas, séries legais, requisitos de software de facturação ou comunicação AGT. Não utilizar como factura fiscal oficial sem validação junto da AGT e especialistas competentes.
O PDF é produzido pela função de impressão do browser, não por um motor de facturação certificado.
