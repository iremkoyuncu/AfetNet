-- =====================================================================
--  AfetNet - 04_viewler.sql : View'lar
--  (hocanin isteri: en az 5 view -> burada 7 tane)
--  Not: 03_fonksiyonlar.sql once calistirilmis olmali.
-- =====================================================================
--  1) v_acil_bekleyen_talepler : karsilanmamis talepler, aciliyete gore
--  2) v_alan_doluluk           : toplanma alanlari doluluk durumu
--  3) v_stok_durumu            : urun bazinda bagis / dagitim / kalan / acik
--  4) v_gonullu_performans     : gonullu basina gorev ve teslimat ozeti
--  5) v_ilce_ozet              : ilce bazinda afetzede, talep, karsilanma orani
--  6) v_afetzede_maskeli       : kisisel veriler maskeli (saha gorevlisi icin)
--  7) v_bagisci_maskeli        : bagisci iletisim bilgileri maskeli
-- =====================================================================
USE afetnet;

-- ---------------------------------------------------------------------
-- 1) Acil bekleyen talepler (kisisel veri icermez, aciliyet skoru ile)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_acil_bekleyen_talepler AS
SELECT t.talep_id,
       fn_aciliyet_skoru(t.talep_id)                   AS aciliyet_skoru,
       il.il_adi,
       ic.ilce_adi,
       ta.alan_adi,
       u.urun_adi,
       k.kategori_adi,
       t.miktar - t.karsilanan_miktar                  AS eksik_miktar,
       u.birim,
       t.durum,
       TIMESTAMPDIFF(HOUR, t.talep_tarihi, NOW())      AS bekleme_saat,
       a.ozel_durum
  FROM ihtiyac_talebi t
  JOIN afetzede       a  ON a.afetzede_id = t.afetzede_id
  JOIN toplanma_alani ta ON ta.alan_id    = a.alan_id
  JOIN ilce           ic ON ic.ilce_id    = ta.ilce_id
  JOIN il                ON il.il_id      = ic.il_id
  JOIN urun           u  ON u.urun_id     = t.urun_id
  JOIN urun_kategori  k  ON k.kategori_id = u.kategori_id
 WHERE t.durum IN ('BEKLIYOR', 'KISMI');

-- ---------------------------------------------------------------------
-- 2) Toplanma alani doluluk
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_alan_doluluk AS
SELECT ta.alan_id,
       il.il_adi,
       ic.ilce_adi,
       ta.alan_adi,
       ta.kapasite,
       COUNT(a.afetzede_id)                            AS mevcut_kisi,
       ta.kapasite - COUNT(a.afetzede_id)              AS bos_yer,
       fn_alan_doluluk_orani(ta.alan_id)               AS doluluk_yuzde,
       CASE
           WHEN ta.durum = 'KAPALI'                          THEN 'KAPALI'
           WHEN COUNT(a.afetzede_id) >= ta.kapasite          THEN 'DOLU'
           WHEN COUNT(a.afetzede_id) >= ta.kapasite * 0.90   THEN 'KRITIK'
           WHEN COUNT(a.afetzede_id) >= ta.kapasite * 0.70   THEN 'YOGUN'
           ELSE 'MUSAIT'
       END                                             AS doluluk_durumu
  FROM toplanma_alani ta
  JOIN ilce      ic ON ic.ilce_id = ta.ilce_id
  JOIN il           ON il.il_id   = ic.il_id
  LEFT JOIN afetzede a ON a.alan_id = ta.alan_id
 GROUP BY ta.alan_id, il.il_adi, ic.ilce_adi, ta.alan_adi, ta.kapasite, ta.durum;

-- ---------------------------------------------------------------------
-- 3) Stok durumu: elde ne var, ne kadar talep bekliyor, acik ne kadar?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_stok_durumu AS
SELECT u.urun_id,
       k.kategori_adi,
       u.urun_adi,
       u.birim,
       COALESCE(b.toplam_bagis, 0)                     AS toplam_bagis,
       COALESCE(b.toplam_bagis, 0) - COALESCE(b.kalan, 0) AS dagitilan,
       COALESCE(b.kalan, 0)                            AS depodaki_kalan,
       COALESCE(t.bekleyen, 0)                         AS bekleyen_talep,
       COALESCE(b.kalan, 0) - COALESCE(t.bekleyen, 0)  AS fark,
       CASE WHEN COALESCE(b.kalan, 0) >= COALESCE(t.bekleyen, 0)
            THEN 'YETERLI' ELSE 'YETERSIZ' END         AS stok_durumu
  FROM urun u
  JOIN urun_kategori k ON k.kategori_id = u.kategori_id
  LEFT JOIN (SELECT urun_id, SUM(miktar) AS toplam_bagis, SUM(kalan_miktar) AS kalan
               FROM bagis GROUP BY urun_id) b ON b.urun_id = u.urun_id
  LEFT JOIN (SELECT urun_id, SUM(miktar - karsilanan_miktar) AS bekleyen
               FROM ihtiyac_talebi
              WHERE durum IN ('BEKLIYOR', 'KISMI')
              GROUP BY urun_id) t ON t.urun_id = u.urun_id;

-- ---------------------------------------------------------------------
-- 4) Gonullu performansi
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_gonullu_performans AS
SELECT g.gonullu_id,
       CONCAT(g.ad, ' ', g.soyad)                      AS gonullu,
       g.uzmanlik,
       g.aktif,
       COALESCE(gr.toplam_gorev, 0)                    AS toplam_gorev,
       COALESCE(gr.tamamlanan, 0)                      AS tamamlanan_gorev,
       COALESCE(gr.calisma_saati, 0)                   AS toplam_calisma_saati,
       COALESCE(ts.teslimat_sayisi, 0)                 AS teslimat_sayisi,
       COALESCE(ts.teslim_edilen_urun, 0)              AS teslim_edilen_urun
  FROM gonullu g
  LEFT JOIN (SELECT gonullu_id,
                    COUNT(*)                                       AS toplam_gorev,
                    SUM(durum = 'TAMAMLANDI')                      AS tamamlanan,
                    SUM(COALESCE(TIMESTAMPDIFF(HOUR, baslangic, bitis), 0)) AS calisma_saati
               FROM gorev GROUP BY gonullu_id) gr ON gr.gonullu_id = g.gonullu_id
  LEFT JOIN (SELECT gonullu_id,
                    COUNT(*)    AS teslimat_sayisi,
                    SUM(miktar) AS teslim_edilen_urun
               FROM teslimat
              WHERE durum = 'TESLIM_EDILDI' AND gonullu_id IS NOT NULL
              GROUP BY gonullu_id) ts ON ts.gonullu_id = g.gonullu_id;

-- ---------------------------------------------------------------------
-- 5) Ilce ozeti
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ilce_ozet AS
SELECT il.il_adi,
       ic.ilce_adi,
       COUNT(DISTINCT ta.alan_id)                      AS alan_sayisi,
       COUNT(DISTINCT a.afetzede_id)                   AS afetzede_sayisi,
       COUNT(t.talep_id)                               AS talep_sayisi,
       SUM(t.durum = 'KARSILANDI')                     AS karsilanan_talep,
       SUM(t.durum IN ('BEKLIYOR', 'KISMI'))           AS bekleyen_talep,
       ROUND(100 * SUM(t.durum = 'KARSILANDI')
             / NULLIF(SUM(t.durum <> 'IPTAL'), 0), 1)  AS karsilanma_orani
  FROM ilce ic
  JOIN il                  ON il.il_id    = ic.il_id
  LEFT JOIN toplanma_alani ta ON ta.ilce_id    = ic.ilce_id
  LEFT JOIN afetzede       a  ON a.alan_id     = ta.alan_id
  LEFT JOIN ihtiyac_talebi t  ON t.afetzede_id = a.afetzede_id
 GROUP BY il.il_adi, ic.ilce_adi;

-- ---------------------------------------------------------------------
-- 6) MASKELI afetzede listesi (saha gorevlisi ve gonullu bunu gorur,
--    ana tabloya erisimleri yoktur -> 07_yetkilendirme.sql)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_afetzede_maskeli AS
SELECT a.afetzede_id,
       fn_maskele_ad(a.ad)                             AS ad,
       fn_maskele_ad(a.soyad)                          AS soyad,
       fn_maskele_tc(a.tc_kimlik)                      AS tc_kimlik,
       fn_maskele_telefon(a.telefon)                   AS telefon,
       fn_yas(a.dogum_tarihi)                          AS yas,
       a.cinsiyet,
       CASE WHEN a.ozel_durum = 'YOK' THEN 'HAYIR'
            ELSE 'EVET' END                            AS ozel_durum_var,  -- detay gizli
       ta.alan_adi,
       a.kayit_tarihi
  FROM afetzede a
  JOIN toplanma_alani ta ON ta.alan_id = a.alan_id;

-- ---------------------------------------------------------------------
-- 7) MASKELI bagisci listesi (raporlama rolu icin)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_bagisci_maskeli AS
SELECT b.bagisci_id,
       b.bagisci_turu,
       CASE WHEN b.bagisci_turu = 'KURUMSAL' THEN b.ad_unvan     -- kurum adi gizli degil
            ELSE fn_maskele_ad(b.ad_unvan) END         AS ad_unvan,
       CONCAT(LEFT(b.kimlik_vergi_no, 2),
              REPEAT('*', CHAR_LENGTH(b.kimlik_vergi_no) - 4),
              RIGHT(b.kimlik_vergi_no, 2))             AS kimlik_vergi_no,
       fn_maskele_telefon(b.telefon)                   AS telefon,
       CONCAT(LEFT(b.eposta, 2), '***@',
              SUBSTRING_INDEX(b.eposta, '@', -1))      AS eposta,
       COUNT(bg.bagis_id)                              AS bagis_sayisi,
       COALESCE(SUM(bg.miktar), 0)                     AS toplam_bagis_miktari
  FROM bagisci b
  LEFT JOIN bagis bg ON bg.bagisci_id = b.bagisci_id
 GROUP BY b.bagisci_id, b.bagisci_turu, b.ad_unvan, b.kimlik_vergi_no, b.telefon, b.eposta;

-- =====================================================================
--  TEST
-- =====================================================================
SELECT * FROM v_acil_bekleyen_talepler ORDER BY aciliyet_skoru DESC LIMIT 10;
SELECT * FROM v_alan_doluluk          ORDER BY doluluk_yuzde DESC LIMIT 10;
SELECT * FROM v_stok_durumu           ORDER BY fark ASC;
SELECT * FROM v_gonullu_performans    ORDER BY teslimat_sayisi DESC LIMIT 10;
SELECT * FROM v_ilce_ozet             ORDER BY bekleyen_talep DESC;
SELECT * FROM v_afetzede_maskeli      LIMIT 10;
SELECT * FROM v_bagisci_maskeli       ORDER BY toplam_bagis_miktari DESC LIMIT 10;
