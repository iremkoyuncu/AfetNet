using System.Globalization;

namespace AfetNet.Web.Services;

/// <summary>Tablolarda kolon basliklari, rozet renkleri ve sayi bicimleri.</summary>
public static class Gorunum
{
    private static readonly CultureInfo Tr = new("tr-TR");

    private static readonly Dictionary<string, string> Basliklar = new()
    {
        ["talep_id"] = "Talep", ["afetzede_id"] = "No", ["teslimat_id"] = "Teslimat", ["gorev_id"] = "Görev",
        ["aciliyet_skoru"] = "Aciliyet", ["il_adi"] = "İl", ["ilce_adi"] = "İlçe", ["il"] = "İl", ["ilce"] = "İlçe",
        ["alan_adi"] = "Toplanma Alanı", ["urun_adi"] = "Ürün", ["urun"] = "Ürün", ["kategori_adi"] = "Kategori",
        ["eksik_miktar"] = "Eksik", ["bekleme_saat"] = "Bekleme (sa)", ["ozel_durum"] = "Özel Durum",
        ["ozel_durum_var"] = "Özel Durum", ["tc_kimlik"] = "TC Kimlik", ["kimlik_vergi_no"] = "TC / VKN",
        ["doluluk_yuzde"] = "Doluluk", ["doluluk_durumu"] = "Durum", ["mevcut_kisi"] = "Mevcut",
        ["depodaki_kalan"] = "Depoda", ["bekleyen_talep"] = "Bekleyen", ["stok_durumu"] = "Stok",
        ["afetzede_sayisi"] = "Afetzede", ["talep_sayisi"] = "Talep", ["karsilanan_talep"] = "Karşılanan",
        ["karsilanma_orani"] = "Karşılanma %", ["alan_sayisi"] = "Alan", ["toplam_bagis"] = "Toplam Bağış",
        ["dagitilan"] = "Dağıtılan", ["gonullu"] = "Gönüllü", ["uzmanlik"] = "Uzmanlık",
        ["tamamlanan_gorev"] = "Tamamlanan", ["toplam_calisma_saati"] = "Çalışma (sa)",
        ["teslimat_sayisi"] = "Teslimat", ["teslim_edilen_urun"] = "Teslim Edilen",
        ["bagisci_turu"] = "Tür", ["ad_unvan"] = "Ad / Unvan", ["eposta"] = "E-posta",
        ["bagis_sayisi"] = "Bağış", ["toplam_bagis_miktari"] = "Toplam", ["teslimat_tarihi"] = "Tarih",
        ["gorev_turu"] = "Görev Türü", ["baslangic"] = "Başlangıç", ["bitis"] = "Bitiş", ["alici"] = "Alıcı",
        ["yas"] = "Yaş", ["ad"] = "Ad", ["soyad"] = "Soyad", ["telefon"] = "Telefon", ["cinsiyet"] = "Cins.",
        ["miktar"] = "Miktar", ["birim"] = "Birim", ["durum"] = "Durum", ["adres"] = "Adres",
        ["kapasite"] = "Kapasite", ["kategori"] = "Kategori",
    };

    public static string Baslik(string kolon) =>
        Basliklar.TryGetValue(kolon, out var b) ? b
        : Tr.TextInfo.ToTitleCase(kolon.Replace('_', ' '));

    /// <summary>Durum benzeri kolonlar icin Bootstrap rozet rengi; rozet degilse null.</summary>
    public static string? RozetRengi(string kolon, object? deger)
    {
        var d = deger?.ToString() ?? "";
        switch (kolon)
        {
            case "durum":
                return d switch
                {
                    "BEKLIYOR" or "ATANDI" => "danger",
                    "KISMI" or "YOLDA" or "DEVAM" => "warning",
                    "KARSILANDI" or "TESLIM_EDILDI" or "TAMAMLANDI" => "success",
                    _ => "secondary",
                };
            case "doluluk_durumu":
                return d switch
                {
                    "DOLU" => "danger", "KRITIK" => "danger", "YOGUN" => "warning",
                    "MUSAIT" => "success", _ => "secondary",
                };
            case "stok_durumu":
                return d == "YETERSIZ" ? "danger" : "success";
            case "ozel_durum":
                return d == "YOK" ? null : "info";
            case "ozel_durum_var":
                return d == "EVET" ? "info" : null;
            case "aciliyet_skoru":
                if (!int.TryParse(d, out var p)) return null;
                return p >= 80 ? "danger" : p >= 60 ? "warning" : "secondary";
        }
        return null;
    }

    public static string Yazi(object? deger) => deger switch
    {
        null => "—",
        DateTime t => t.ToString("dd.MM.yyyy HH:mm", Tr),
        DateOnly t => t.ToString("dd.MM.yyyy", Tr),
        decimal m => m.ToString("0.##", Tr),
        double m => m.ToString("0.##", Tr),
        int or long or uint or ulong or short or ushort => Convert.ToInt64(deger).ToString("N0", Tr),
        _ => deger.ToString()!.Replace('_', ' '),
    };

    public static decimal Sayi(object? deger) =>
        deger == null ? 0 : Convert.ToDecimal(deger, CultureInfo.InvariantCulture);
}
