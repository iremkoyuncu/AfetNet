using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class TaleplerController : TemelController
{
    public TaleplerController(Db db) : base(db) { }

    /// <summary>Aciliyet skoruna gore bekleyen talepler (v_acil_bekleyen_talepler).</summary>
    public async Task<IActionResult> Index(string? kategori)
    {
        var sonuc = await Db.SorguAsync(@"
            SELECT talep_id, aciliyet_skoru, il_adi, ilce_adi, alan_adi, urun_adi, kategori_adi,
                   eksik_miktar, birim, durum, bekleme_saat, ozel_durum
              FROM v_acil_bekleyen_talepler
             WHERE (@kategori IS NULL OR kategori_adi = @kategori)
             ORDER BY aciliyet_skoru DESC, bekleme_saat DESC
             LIMIT 100", ("kategori", string.IsNullOrEmpty(kategori) ? null : kategori));

        ViewBag.Kategoriler = await Db.SorguAsync("SELECT kategori_adi FROM urun_kategori ORDER BY oncelik_puani DESC");
        ViewBag.SeciliKategori = kategori;
        return View(sonuc);
    }

    /// <summary>Tek talebi eslestir: sp_talep_eslestir</summary>
    [HttpPost]
    public async Task<IActionResult> Eslestir(int id)
    {
        var s = await Db.ProsedurAsync("sp_talep_eslestir", new[] { "verilen" }, ("talep", id));
        var verilen = Convert.ToInt32(s.Ciktilar.GetValueOrDefault("verilen") ?? 0);
        if (s.Basarili && verilen == 0)
            Bildir($"#{id} numaralı talep için stokta uygun ürün bulunamadı.", "warning");
        else
            Bildir(s, $"#{id} numaralı talep eşleştirildi: {verilen} birim yola çıktı.");
        return RedirectToAction(nameof(Index));
    }

    /// <summary>En acil N talebi eslestir: sp_toplu_eslestir</summary>
    [HttpPost]
    public async Task<IActionResult> TopluEslestir(int adet = 20)
    {
        adet = Math.Clamp(adet, 1, 500);
        var s = await Db.ProsedurAsync("sp_toplu_eslestir",
            new[] { "islenen", "karsilanan", "toplam" }, ("adet", adet));
        Bildir(s, $"En acil {s.Ciktilar.GetValueOrDefault("islenen")} talep işlendi, " +
                  $"{s.Ciktilar.GetValueOrDefault("karsilanan")} tanesine ürün gönderildi " +
                  $"(toplam {s.Ciktilar.GetValueOrDefault("toplam")} birim).");
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> Yeni(int? afetzedeId)
    {
        ViewBag.Urunler = await Db.SorguAsync(@"
            SELECT u.urun_id, u.urun_adi, k.kategori_adi, u.birim
              FROM urun u JOIN urun_kategori k ON k.kategori_id = u.kategori_id
             ORDER BY k.oncelik_puani DESC, u.urun_adi");
        ViewBag.AfetzedeId = afetzedeId;
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Yeni(int afetzedeId, int urunId, int miktar, string? aciklama)
    {
        var s = await Db.IslemAsync(@"
            INSERT INTO ihtiyac_talebi (afetzede_id, urun_id, miktar, aciklama)
            VALUES (@afetzede, @urun, @miktar, @aciklama)",
            ("afetzede", afetzedeId), ("urun", urunId), ("miktar", miktar),
            ("aciklama", string.IsNullOrWhiteSpace(aciklama) ? null : aciklama));

        Bildir(s, $"Talep kaydedildi (#{s.Ciktilar.GetValueOrDefault("son_id")}). Aciliyet skoruna göre listede yerini aldı.");
        return s.Basarili ? RedirectToAction(nameof(Index)) : RedirectToAction(nameof(Yeni), new { afetzedeId });
    }
}
