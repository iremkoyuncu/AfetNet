namespace AfetNet.Web.Services;

/// <summary>Oturum (session) anahtarlari ve rol yardimcilari.</summary>
public static class Oturum
{
    public const string Kullanici = "kullanici";
    public const string Sifre = "sifre";
    public const string Rol = "rol";

    public const string Yonetici = "yonetici";
    public const string Saha = "saha";
    public const string Gonullu = "gonullu";
    public const string Raporlama = "raporlama";
    public const string Uygulama = "uygulama";

    /// <summary>CURRENT_ROLE() ciktisindan ("`rol_saha`@`%`") rol adini cikarir.</summary>
    public static string RolCoz(string currentRole)
    {
        var r = currentRole.ToLowerInvariant();
        if (r.Contains("rol_saha")) return Saha;
        if (r.Contains("rol_gonullu")) return Gonullu;
        if (r.Contains("rol_raporlama")) return Raporlama;
        if (r.Contains("rol_uygulama")) return Uygulama;
        return Yonetici; // rol_yonetici veya root (rol yok)
    }

    public static string RolAdi(string? rol) => rol switch
    {
        Yonetici => "AFAD Yöneticisi",
        Saha => "Saha Görevlisi",
        Gonullu => "Gönüllü",
        Raporlama => "Raporlama",
        Uygulama => "Uygulama Hesabı",
        _ => "-"
    };

    public static string RolRengi(string? rol) => rol switch
    {
        Yonetici => "danger",
        Saha => "primary",
        Gonullu => "success",
        Raporlama => "secondary",
        _ => "dark"
    };

    /// <summary>Sunumda kolaylik olsun diye giris ekranindaki hazir kullanicilar.</summary>
    public static readonly (string Kullanici, string Sifre, string Aciklama)[] DemoKullanicilar =
    {
        ("afad_yonetici",   "Yonetici2026!", "AFAD Yöneticisi – tüm veriler açık"),
        ("saha_gorevlisi",  "Saha2026!",     "Saha Görevlisi – kişisel veriler maskeli"),
        ("gonullu1",        "Gonullu2026!",  "Gönüllü – sadece kendi teslimatları"),
        ("rapor_kullanici", "Rapor2026!",    "Raporlama – sadece istatistik"),
    };
}
