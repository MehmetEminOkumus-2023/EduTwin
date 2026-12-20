const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

class SupabaseRequestError extends Error {
  constructor(readonly status: number) {
    super(`Supabase request failed (${status})`);
  }
}

async function serviceRequest(path: string, init: RequestInit = {}) {
  const response = await fetch(`${supabaseUrl}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      "Content-Type": "application/json",
      ...init.headers,
    },
  });
  const text = await response.text();
  if (!response.ok) throw new SupabaseRequestError(response.status);
  return text ? JSON.parse(text) : null;
}

async function sha256(value: string) {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function randomToken() {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function sendConsentEmail(userId: string, guardianInput: unknown, accessToken: string) {
  const resendKey = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("EDUTWIN_FROM_EMAIL");
  const siteUrl = Deno.env.get("EDUTWIN_SITE_URL");
  if (!resendKey || !from || !siteUrl) {
    return json({ error: "E-posta gönderimi sunucuda yapılandırılmamış." }, 503);
  }
  let baseUrl: URL;
  try {
    baseUrl = new URL(siteUrl);
  } catch {
    return json({ error: "EduTwin site adresi sunucuda geçersiz." }, 500);
  }
  if (baseUrl.protocol !== "https:") return json({ error: "EduTwin site adresi HTTPS olmalı." }, 500);

  const userResponse = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: anonKey, Authorization: `Bearer ${accessToken}` },
  });
  if (!userResponse.ok) return json({ error: "Oturum doğrulanamadı." }, 401);
  const user = await userResponse.json();
  if (user.id !== userId || !user.email) return json({ error: "Oturum doğrulanamadı." }, 401);

  const profiles = await serviceRequest(
    `profiles?select=id,nick,email,age,guardian_email,parent_consent_status&id=eq.${encodeURIComponent(userId)}&limit=1`,
  );
  const profile = profiles?.[0];
  if (!profile || profile.age == null || profile.age >= 18) {
    return json({ error: "Bu hesap için veli onayı gerekmiyor." }, 400);
  }
  if (profile.parent_consent_status === "approved") {
    return json({ error: "Veli onayı bu hesap için zaten kaydedildi." }, 409);
  }

  const guardianEmail = String(guardianInput || profile.guardian_email || "").trim().toLowerCase();
  if (!emailPattern.test(guardianEmail)) return json({ error: "Geçerli bir veli e-postası girin." }, 400);
  if (guardianEmail === String(user.email).trim().toLowerCase()) {
    return json({ error: "Veli e-postası öğrenci e-postasından farklı olmalı." }, 400);
  }

  const recent = await serviceRequest(
    `parent_consent_requests?select=id&student_id=eq.${encodeURIComponent(userId)}&created_at=gt.${encodeURIComponent(new Date(Date.now() - 60_000).toISOString())}&limit=1`,
  );
  if (recent?.length) return json({ error: "Yeni bir onay e-postası göndermeden önce bir dakika bekleyin." }, 429);

  const now = new Date().toISOString();
  const updatedProfiles = await serviceRequest(
    `profiles?id=eq.${encodeURIComponent(userId)}&parent_consent_status=neq.approved`,
    {
      method: "PATCH",
      headers: { Prefer: "return=representation" },
      body: JSON.stringify({ guardian_email: guardianEmail, parent_consent_status: "pending" }),
    },
  );
  if (!updatedProfiles?.length) return json({ error: "Veli onayı bu hesap için zaten kaydedildi." }, 409);
  await serviceRequest(
    `parent_consent_requests?student_id=eq.${encodeURIComponent(userId)}&consumed_at=is.null`,
    { method: "PATCH", body: JSON.stringify({ consumed_at: now }) },
  );

  const token = randomToken();
  const tokenHash = await sha256(token);
  const expiresAt = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
  await serviceRequest("parent_consent_requests", {
    method: "POST",
    headers: { Prefer: "return=minimal" },
    body: JSON.stringify({
      student_id: userId,
      guardian_email: guardianEmail,
      token_hash: tokenHash,
      expires_at: expiresAt,
    }),
  });

  baseUrl.searchParams.set("guardian_consent", token);
  const link = baseUrl.toString();
  const nickname = String(profile.nick || "öğrenci").replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[char]!);

  const mailResponse = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${resendKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from,
      to: [guardianEmail],
      subject: "EduTwin veli onayı",
      html: `<p>Merhaba,</p><p>${nickname} takma adlı öğrenci için EduTwin hesabı açma talebi alındı.</p><p>Veli veya vasisi olarak onay vermek için aşağıdaki bağlantıyı açıp onay düğmesine basın. Bağlantı 24 saat içinde ve yalnızca bir kez kullanılabilir.</p><p><a href="${link}">EduTwin veli onayını incele</a></p><p>Bu talebi siz başlatmadıysanız bu e-postayı yok sayabilirsiniz.</p>`,
      text: `EduTwin'de ${profile.nick || "öğrenci"} için veli onayı talebi alındı. Onaylamak için bağlantıyı açın: ${link}\nBağlantı 24 saat içinde ve yalnızca bir kez kullanılabilir.`,
    }),
  });
  if (!mailResponse.ok) {
    await serviceRequest(
      `parent_consent_requests?token_hash=eq.${tokenHash}`,
      { method: "PATCH", body: JSON.stringify({ consumed_at: new Date().toISOString() }) },
    );
    return json({ error: "Onay e-postası gönderilemedi. Gönderici adresi ve Resend ayarlarını kontrol edin." }, 502);
  }
  return json({ sent: true });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Yalnızca POST desteklenir." }, 405);

  let body: Record<string, unknown>;
  try {
    body = await request.json();
  } catch {
    return json({ error: "Geçersiz istek gövdesi." }, 400);
  }

  if (body.action === "confirm") {
    const token = String(body.token || "");
    if (!/^[a-f0-9]{64}$/.test(token)) return json({ error: "Onay bağlantısı geçersiz veya süresi dolmuş." }, 400);
    try {
      await serviceRequest("rpc/confirm_parent_consent", {
        method: "POST",
        body: JSON.stringify({ p_token_hash: await sha256(token) }),
      });
      return json({ confirmed: true });
    } catch (error) {
      if (error instanceof SupabaseRequestError && error.status === 400) {
        return json({ error: "Onay bağlantısı geçersiz, süresi dolmuş veya daha önce kullanılmış." }, 400);
      }
      return json({ error: "Onay servisi şu anda kullanılamıyor. Lütfen daha sonra tekrar deneyin." }, 500);
    }
  }

  const authorization = request.headers.get("Authorization") || "";
  const accessToken = authorization.replace(/^Bearer\s+/i, "");
  const userId = typeof body.user_id === "string" ? body.user_id : "";
  if (!accessToken || !userId) return json({ error: "Oturum açıp tekrar deneyin." }, 401);

  try {
    return await sendConsentEmail(userId, body.guardian_email, accessToken);
  } catch {
    return json({ error: "Veli onay e-postası gönderilemedi. Biraz sonra tekrar deneyin." }, 500);
  }
});
