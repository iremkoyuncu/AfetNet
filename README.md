# 🆘 AfetNet – Afet Sonrası İhtiyaç–Yardım Eşleştirme Sistemi

Deprem gibi büyük afetlerden sonra toplanma alanlarındaki afetzedelerin ihtiyaçlarını kaydeden, gelen bağışları **aciliyet sırasına göre** bu ihtiyaçlarla eşleştiren, gönüllülere görev dağıtan ve kişisel verileri **rol bazlı yetkilendirme ve maskeleme** ile koruyan bir veritabanı sistemi.

> Veritabanı Yönetim Sistemleri dersi projesi · MySQL 8.0 · ASP.NET Core 8 MVC

---

## İsterler ve karşılıkları

| İster | Karşılığı | Dosya |
|---|---|---|
| En az 6 varlık | 12 tablo | `sql/01_tablolar.sql` |
| Normalizasyon, ER modeli | 3NF (il → ilçe → alan ayrımı, çoka-çok için ara tablolar) | `sql/01_tablolar.sql` |
| Anahtar ve veri bütünlüğü stratejisi | PK, FK + bilinçli `ON DELETE` kuralları, transaction, trigger | `sql/01`, `sql/05` |
| En az 3 türde 5 constraint | PRIMARY KEY, FOREIGN KEY, UNIQUE, CHECK, NOT NULL / DEFAULT | `sql/01_tablolar.sql` |
| Sorgu performansı | Bileşik ve covering index'ler, sargable sorgu, EXPLAIN öncesi / sonrası | `sql/06_performans.sql` |
| En az 2 stored procedure | 6 prosedür | `sql/05`, `sql/07` |
| En az 5 view | 9 view | `sql/04`, `sql/07` |
| En az 2 kullanıcı tanımlı fonksiyon | 6 fonksiyon | `sql/03_fonksiyonlar.sql` |
| Yetkilendirme ve maskeleme | 5 rol, kolon ve satır bazlı yetki, maskeli view'lar | `sql/07_yetkilendirme.sql` |
| Ön yüz | ASP.NET Core MVC web uygulaması | `AfetNet.Web/` |

## Veritabanı

### ER diyagramı

![ER Diyagramı](er_diyagrami.png)

**Tablolar:** `il`, `ilce`, `toplanma_alani`, `afetzede`, `urun_kategori`, `urun`, `ihtiyac_talebi`, `bagisci`, `bagis`, `gonullu`, `gorev`, `teslimat`

**Fonksiyonlar:** `fn_aciliyet_skoru` (kategori 40 + yaş 20 + özel durum 20 + bekleme 20 = 100 puan), `fn_alan_doluluk_orani`, `fn_maskele_tc`, `fn_maskele_telefon`, `fn_maskele_ad`, `fn_yas`

**View'lar:** `v_acil_bekleyen_talepler`, `v_alan_doluluk`, `v_stok_durumu`, `v_gonullu_performans`, `v_ilce_ozet`, `v_afetzede_maskeli`, `v_bagisci_maskeli`, `v_teslimatlarim`, `v_gorevlerim`

**Prosedürler:** `sp_talep_eslestir` (transaction + cursor + FEFO), `sp_toplu_eslestir`, `sp_gonullu_gorev_ata`, `sp_afetzede_kaydet`, `sp_teslimat_tamamla`, `sp_teslimatimi_tamamla`

**Roller:**

| Kullanıcı | Şifre | Rol | Görebildiği |
|---|---|---|---|
| `afad_yonetici` | `Yonetici2026!` | rol_yonetici | Her şey, açık veri |
| `saha_gorevlisi` | `Saha2026!` | rol_saha | Maskeli afetzede, talep girişi, eşleştirme |
| `gonullu1` | `Gonullu2026!` | rol_gonullu | Sadece kendi teslimat ve görevleri (satır bazlı) |
| `rapor_kullanici` | `Rapor2026!` | rol_raporlama | Sadece toplu istatistik |
| `afetnet_app` | `App2026!` | rol_uygulama | View okur, sadece prosedür çalıştırır |

> Test verileri tamamen rastgele ve hayalidir (6.300 afetzede, 10.000 talep, 2.000 bağış).

## Kurulum

### 1. Veritabanı

Scriptleri **sırayla** çalıştırın. `02_veriler.sql` büyük olduğu için komut satırından yüklenmesi önerilir:

```bat
cd sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 01_tablolar.sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p afetnet < 02_veriler.sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p afetnet < 03_fonksiyonlar.sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p afetnet < 04_viewler.sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p afetnet < 05_prosedurler.sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p afetnet < 06_performans.sql
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p afetnet < 07_yetkilendirme.sql
```

03–07 arası dosyalar MySQL Workbench'te açılıp ⚡ ile de çalıştırılabilir.

### 2. Web uygulaması

1. `AfetNet.sln` dosyasını **Visual Studio 2022** ile açın (MySqlConnector paketi otomatik iner).
2. MySQL farklı bir sunucu/portta ise `AfetNet.Web/appsettings.json` içindeki `Veritabani` ayarlarını düzenleyin.
3. **F5** ile çalıştırın → `http://localhost:5080`

Ya da komut satırından: `cd AfetNet.Web` → `dotnet run`

## Ön yüz

Uygulama tek bir "süper kullanıcı" ile değil, **giriş yapan kişinin kendi MySQL hesabıyla** bağlanır. Böylece maskeleme ve yetki kararlarını uygulama değil, doğrudan veritabanı verir.

| Sayfa | Kullandığı nesneler |
|---|---|
| Panel | `v_alan_doluluk`, `v_stok_durumu`, `v_ilce_ozet` |
| Acil Talepler | `v_acil_bekleyen_talepler`, `fn_aciliyet_skoru`, `sp_talep_eslestir`, `sp_toplu_eslestir` |
| Afetzedeler | `afetzede` (yetki yoksa otomatik `v_afetzede_maskeli`), `sp_afetzede_kaydet` |
| Görev Ata | `sp_gonullu_gorev_ata` |
| Görevlerim (gönüllü) | `v_teslimatlarim`, `v_gorevlerim`, `sp_teslimatimi_tamamla` |
| Raporlar | `v_ilce_ozet`, `v_stok_durumu`, `v_gonullu_performans`, `v_bagisci_maskeli` |
| Yetki Testi | Aynı sorguları giriş yapan kullanıcıyla çalıştırıp izin / ret sonuçlarını gösterir |

## Klasör yapısı

```
AfetNet/
├── sql/                 01–07 arası veritabanı scriptleri
├── AfetNet.Web/         ASP.NET Core 8 MVC ön yüz
│   ├── Controllers/
│   ├── Services/        Db.cs (veritabanı erişimi), Oturum.cs, Gorunum.cs
│   ├── Views/
│   └── wwwroot/
└── AfetNet.sln
```

## Proje bağlantıları

- **GitHub reposu:** https://github.com/iremkoyuncu/AfetNet
- **Trello panosu:** https://trello.com/b/CFwq8zqY/afetnet-vtys-projesi

Hazırlayan: İrem Koyuncu
