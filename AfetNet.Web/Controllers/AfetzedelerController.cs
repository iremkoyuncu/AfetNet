using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class AfetzedelerController : TemelController
{
    public AfetzedelerController(Db db) : base(db) { }

    /// <summary>
    /// Once HAM tabloyu okumayi dener. Veritabani buna izin vermezse (saha gorevlisi)
    /// maskeli view'a duser. Yani maskelemeye uygulama degil, MySQL karar verir.
    /// </summary>
    public async Task<IActionResult> Index(string? ara)
    {
        ara = string.IsNullOrWhiteSpace(ara) ? null : ara.Trim();

        var sonuc = await Db.SorguAsync(@"
            SELECT a.afetzede_id, a.ad, a.soyad, a.tc_kimlik, a.telefon,
                   fn_yas(a.dogum_tarihi) AS yas, a.cinsiyet, a.ozel_durum, ta.alan_adi
              FROM afetzede a
              JOIN toplanma_alani ta ON ta.alan_id = a.alan_id
             WHERE @ara IS NULL
                OR a.soyad LIKE CONCAT(@ara, '%')
                OR a.ad    LIKE CONCAT(@ara, '%')
                OR a.tc_kimlik = @ara
                OR ta.alan_adi LIKE CONCAT('%', @ara, '%')
             ORDER BY a.afetzede_id DESC
             LIMIT 200", ("ara", ara));

        ViewBag.Maskeli = false;
        if (sonuc.YetkiHatasi)
        {
            ViewBag.Maskeli = true;
            ViewBag.YetkiMesaji = sonuc.Hata;
            sonuc = await Db.SorguAsync(@"
                SELECT afetzede_id, ad, soyad, tc_kimlik, telefon, yas, cinsiyet, ozel_durum_var, alan_adi
                  FROM v_afetzede_maskeli
                 WHERE @ara IS NULL
                    OR CAST(afetzede_id AS CHAR) = @ara
                    OR alan_adi LIKE CONCAT('%', @ara, '%')
                 ORDER BY afetzede_id DESC
                 LIMIT 200", ("ara", ara));
        }

        ViewBag.Ara = ara;
        return View(sonuc);
    }

    [HttpGet]
    public async Task<IActionResult> Ekle()
    {
        ViewBag.Alanlar = await AlanlariGetir();
        return View();
    }

    /// <summary>sp_afetzede_kaydet: alan doluysa ayni ilcede bos alana yonlendirir.</summary>
    [HttpPost]
    public async Task<IActionResult> Ekle(string tc, string ad, string soyad, DateTime dogum,
                                          string cinsiyet, string? telefon, string ozelDurum, int alanId)
    {
        var s = await Db.ProsedurAsync("sp_afetzede_kaydet", new[] { "yeni_id", "mesaj" },
            ("tc", tc?.Trim()), ("ad", ad?.Trim()), ("soyad", soyad?.Trim()),
            ("dogum", dogum.ToString("yyyy-MM-dd")), ("cinsiyet", cinsiyet),
            ("telefon", string.IsNullOrWhiteSpace(telefon) ? null : telefon.Trim()),
            ("ozel", ozelDurum), ("alan", alanId));

        if (s.Basarili)
        {
            var id = s.Ciktilar.GetValueOrDefault("yeni_id");
            var mesaj = s.Ciktilar.GetValueOrDefault("mesaj")?.ToString();
            var yonlendi = mesaj?.StartsWith("Secilen alan dolu") == true;
            Bildir($"Afetzede #{id} kaydedildi. {mesaj}", yonlendi ? "info" : "success");
            return RedirectToAction("Yeni", "Talepler", new { afetzedeId = id });
        }

        Bildir(s, "");
        ViewBag.Alanlar = await AlanlariGetir();
        return View();
    }

    private Task<SorguSonucu> AlanlariGetir() => Db.SorguAsync(@"
        SELECT alan_id, CONCAT(il_adi, ' / ', ilce_adi, ' - ', alan_adi) AS ad,
               doluluk_yuzde, doluluk_durumu
          FROM v_alan_doluluk
         WHERE doluluk_durumu <> 'KAPALI'
         ORDER BY il_adi, ilce_adi, alan_adi");
}
