-- =====================================================================
--  AfetNet - 07_yetkilendirme.sql : Roller, kullanicilar, maskeleme
--  Not: 01-06 arasi scriptler once calistirilmis olmali. root ile calistirin.
-- =====================================================================
--  Yaklasim (MySQL Community'de hazir "data masking" yoktur):
--   1) ROL TABANLI YETKI : her is rolu icin bir MySQL ROLE, kullanicilar role baglanir
--   2) VIEW ILE MASKELEME: hassas tabloya erisim YOK, sadece maskeli view'a erisim VAR
--      (view'lar DEFINER yetkisiyle calistigi icin kullanici alttaki tabloyu goremez)
--   3) KOLON BAZLI YETKI : saha gorevlisi afetzede tablosunda sadece zararsiz kolonlari gorur
--   4) SATIR BAZLI YETKI : gonullu sadece KENDI teslimat ve gorevlerini gorur (USER())
--   5) EN AZ YETKI       : uygulama kullanicisi tablolara yazamaz, sadece prosedur calistirir
--
--   Rol              Kullanici          Sifre            Ne gorur / ne yapar
--   rol_yonetici     afad_yonetici      Yonetici2026!    her sey, acik veri
--   rol_saha         saha_gorevlisi     Saha2026!        maskeli afetzede, talep girer
--   rol_gonullu      gonullu1           Gonullu2026!     sadece kendi teslimatlari
--   rol_raporlama    rapor_kullanici    Rapor2026!       sadece toplu istatistik
--   rol_uygulama     afetnet_app        App2026!         view okur + prosedur calistirir
-- =====================================================================
USE afetnet;

-- ---------------------------------------------------------------------
-- 0) Gonullu <-> veritabani kullanicisi eslesmesi (satir bazli yetki icin)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS _kolon_ekle_yoksa;
DELIMITER $$
CREATE PROCEDURE _kolon_ekle_yoksa()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                    WHERE table_schema = DATABASE()
                      AND table_name   = 'gonullu'
                      AND column_name  = 'db_kullanici') THEN
        ALTER TABLE gonullu
            ADD COLUMN db_kullanici VARCHAR(32) NULL,
            ADD CONSTRAINT uq_gonullu_db_kullanici UNIQUE (db_kullanici);
    END IF;
END$$
DELIMITER ;
CALL _kolon_ekle_yoksa();
DROP PROCEDURE _kolon_ekle_yoksa;

UPDATE gonullu SET db_kullanici = 'gonullu1' WHERE gonullu_id = 1;

-- Demo icin: 1 numarali gonulluye, kimseye atanmamis 5 "YOLDA" teslimat ver
UPDATE teslimat SET gonullu_id = 1
 WHERE durum = 'YOLDA' AND gonullu_id IS NULL
 ORDER BY teslimat_id
 LIMIT 5;

-- ---------------------------------------------------------------------
-- 1) Satir bazli view'lar: gonullu SADECE kendisine ait kayitlari gorur
--    USER() = baglanan kullanici (view DEFINER ile calissa da degismez)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_teslimatlarim AS
SELECT t.teslimat_id,
       t.durum,
       ta.alan_adi,
       ta.adres,
       u.urun_adi,
       t.miktar,
       u.birim,
       CONCAT(fn_maskele_ad(a.ad), ' ', fn_maskele_ad(a.soyad)) AS alici,
       t.teslimat_tarihi
  FROM teslimat t
  JOIN gonullu        g  ON g.gonullu_id  = t.gonullu_id
  JOIN ihtiyac_talebi it ON it.talep_id   = t.talep_id
  JOIN afetzede       a  ON a.afetzede_id = it.afetzede_id
  JOIN toplanma_alani ta ON ta.alan_id    = a.alan_id
  JOIN urun           u  ON u.urun_id     = it.urun_id
 WHERE g.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

CREATE OR REPLACE VIEW v_gorevlerim AS
SELECT gr.gorev_id,
       gr.gorev_turu,
       gr.durum,
       ta.alan_adi,
       ta.adres,
       gr.baslangic,
       gr.bitis
  FROM gorev gr
  JOIN gonullu        g  ON g.gonullu_id = gr.gonullu_id
  JOIN toplanma_alani ta ON ta.alan_id   = gr.alan_id
 WHERE g.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

-- Gonullu sadece KENDI teslimatini tamamlayabilir (baskasinin ID'sini veremez)
DROP PROCEDURE IF EXISTS sp_teslimatimi_tamamla;
DELIMITER $$
CREATE PROCEDURE sp_teslimatimi_tamamla(IN p_teslimat_id INT UNSIGNED)
BEGIN
    DECLARE v_gonullu_id INT UNSIGNED;

    SELECT gonullu_id INTO v_gonullu_id
      FROM gonullu
     WHERE db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

    IF v_gonullu_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu kullanici bir gonullu hesabina bagli degil.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM teslimat
                    WHERE teslimat_id = p_teslimat_id AND gonullu_id = v_gonullu_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu teslimat size ait degil.';
    END IF;

    CALL sp_teslimat_tamamla(p_teslimat_id, v_gonullu_id);
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 2) Eski kullanici/rolleri temizle (script tekrar calistirilabilsin)
-- ---------------------------------------------------------------------
DROP USER IF EXISTS 'afad_yonetici'@'localhost',
                    'saha_gorevlisi'@'localhost',
                    'gonullu1'@'localhost',
                    'rapor_kullanici'@'localhost',
                    'afetnet_app'@'localhost';
DROP ROLE IF EXISTS 'rol_yonetici', 'rol_saha', 'rol_gonullu', 'rol_raporlama', 'rol_uygulama';

-- ---------------------------------------------------------------------
-- 3) ROLLER
-- ---------------------------------------------------------------------
CREATE ROLE 'rol_yonetici', 'rol_saha', 'rol_gonullu', 'rol_raporlama', 'rol_uygulama';

-- 3a) YONETICI (AFAD): veritabanindaki her seye tam erisim (sema degistiremez)
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE, SHOW VIEW
   ON afetnet.* TO 'rol_yonetici';

-- 3b) SAHA GOREVLISI
--   - Afetzedeyi sadece MASKELI view'dan gorur
GRANT SELECT ON afetnet.v_afetzede_maskeli       TO 'rol_saha';
GRANT SELECT ON afetnet.v_acil_bekleyen_talepler TO 'rol_saha';
GRANT SELECT ON afetnet.v_alan_doluluk           TO 'rol_saha';
GRANT SELECT ON afetnet.v_stok_durumu            TO 'rol_saha';
--   - Referans tablolar (kisisel veri yok)
GRANT SELECT ON afetnet.il             TO 'rol_saha';
GRANT SELECT ON afetnet.ilce           TO 'rol_saha';
GRANT SELECT ON afetnet.toplanma_alani TO 'rol_saha';
GRANT SELECT ON afetnet.urun           TO 'rol_saha';
GRANT SELECT ON afetnet.urun_kategori  TO 'rol_saha';
--   - KOLON BAZLI: afetzede tablosunda TC, ad, telefon, ozel durum GORUNMEZ
GRANT SELECT (afetzede_id, alan_id, cinsiyet, kayit_tarihi) ON afetnet.afetzede TO 'rol_saha';
--   - KOLON BAZLI: talep girebilir ama durum / karsilanan miktari degistiremez
GRANT SELECT ON afetnet.ihtiyac_talebi TO 'rol_saha';
GRANT INSERT (afetzede_id, urun_id, miktar, aciklama) ON afetnet.ihtiyac_talebi TO 'rol_saha';
--   - Is akisi prosedurleri
GRANT EXECUTE ON PROCEDURE afetnet.sp_afetzede_kaydet   TO 'rol_saha';
GRANT EXECUTE ON PROCEDURE afetnet.sp_talep_eslestir    TO 'rol_saha';
GRANT EXECUTE ON PROCEDURE afetnet.sp_toplu_eslestir    TO 'rol_saha';
GRANT EXECUTE ON PROCEDURE afetnet.sp_gonullu_gorev_ata TO 'rol_saha';

-- 3c) GONULLU: sadece kendi kayitlari (satir bazli view) + kendi teslimatini kapatma
GRANT SELECT  ON afetnet.v_teslimatlarim                  TO 'rol_gonullu';
GRANT SELECT  ON afetnet.v_gorevlerim                     TO 'rol_gonullu';
GRANT EXECUTE ON PROCEDURE afetnet.sp_teslimatimi_tamamla TO 'rol_gonullu';

-- 3d) RAPORLAMA (bagiscilar, basin, belediye): sadece toplu istatistik, kisi verisi yok
GRANT SELECT ON afetnet.v_stok_durumu        TO 'rol_raporlama';
GRANT SELECT ON afetnet.v_ilce_ozet          TO 'rol_raporlama';
GRANT SELECT ON afetnet.v_alan_doluluk       TO 'rol_raporlama';
GRANT SELECT ON afetnet.v_gonullu_performans TO 'rol_raporlama';
GRANT SELECT ON afetnet.v_bagisci_maskeli    TO 'rol_raporlama';

-- 3e) UYGULAMA (web arayuzu): view'lari okur, tum degisiklikleri PROSEDURLE yapar.
--     Tablolara dogrudan INSERT/UPDATE/DELETE yetkisi YOK -> SQL injection olsa bile
--     saldirgan tabloyu silemez/degistiremez.
GRANT SELECT  ON afetnet.v_acil_bekleyen_talepler TO 'rol_uygulama';
GRANT SELECT  ON afetnet.v_alan_doluluk           TO 'rol_uygulama';
GRANT SELECT  ON afetnet.v_stok_durumu            TO 'rol_uygulama';
GRANT SELECT  ON afetnet.v_gonullu_performans     TO 'rol_uygulama';
GRANT SELECT  ON afetnet.v_ilce_ozet              TO 'rol_uygulama';
GRANT SELECT  ON afetnet.v_afetzede_maskeli       TO 'rol_uygulama';
GRANT SELECT  ON afetnet.v_bagisci_maskeli        TO 'rol_uygulama';
GRANT SELECT  ON afetnet.il                       TO 'rol_uygulama';
GRANT SELECT  ON afetnet.ilce                     TO 'rol_uygulama';
GRANT SELECT  ON afetnet.toplanma_alani           TO 'rol_uygulama';
GRANT SELECT  ON afetnet.urun                     TO 'rol_uygulama';
GRANT SELECT  ON afetnet.urun_kategori            TO 'rol_uygulama';
GRANT EXECUTE ON afetnet.*                        TO 'rol_uygulama';

-- ---------------------------------------------------------------------
-- 4) KULLANICILAR
-- ---------------------------------------------------------------------
CREATE USER 'afad_yonetici'@'localhost'   IDENTIFIED BY 'Yonetici2026!';
CREATE USER 'saha_gorevlisi'@'localhost'  IDENTIFIED BY 'Saha2026!';
CREATE USER 'gonullu1'@'localhost'        IDENTIFIED BY 'Gonullu2026!';
CREATE USER 'rapor_kullanici'@'localhost' IDENTIFIED BY 'Rapor2026!';
CREATE USER 'afetnet_app'@'localhost'     IDENTIFIED BY 'App2026!';

GRANT 'rol_yonetici'  TO 'afad_yonetici'@'localhost';
GRANT 'rol_saha'      TO 'saha_gorevlisi'@'localhost';
GRANT 'rol_gonullu'   TO 'gonullu1'@'localhost';
GRANT 'rol_raporlama' TO 'rapor_kullanici'@'localhost';
GRANT 'rol_uygulama'  TO 'afetnet_app'@'localhost';

-- Roller giriste otomatik aktif olsun
SET DEFAULT ROLE ALL TO
    'afad_yonetici'@'localhost',
    'saha_gorevlisi'@'localhost',
    'gonullu1'@'localhost',
    'rapor_kullanici'@'localhost',
    'afetnet_app'@'localhost';

FLUSH PRIVILEGES;

-- ---------------------------------------------------------------------
-- 5) KONTROL
-- ---------------------------------------------------------------------
SHOW GRANTS FOR 'saha_gorevlisi'@'localhost' USING 'rol_saha';
SHOW GRANTS FOR 'gonullu1'@'localhost'       USING 'rol_gonullu';
SHOW GRANTS FOR 'rapor_kullanici'@'localhost' USING 'rol_raporlama';

-- =====================================================================
--  SUNUM DEMOSU (Workbench'te her kullanici icin ayri baglanti acin)
-- =====================================================================
--  saha_gorevlisi ile:
--     SELECT * FROM afetnet.afetzede;                -> HATA (TC, ad... yetkisi yok)
--     SELECT afetzede_id, alan_id FROM afetnet.afetzede;   -> CALISIR (kolon bazli)
--     SELECT * FROM afetnet.v_afetzede_maskeli;      -> CALISIR, veriler MASKELI
--     DELETE FROM afetnet.ihtiyac_talebi;            -> HATA
--
--  afad_yonetici ile:
--     SELECT * FROM afetnet.afetzede;                -> CALISIR, veriler ACIK
--
--  gonullu1 ile:
--     SELECT * FROM afetnet.v_teslimatlarim;         -> sadece KENDI 5 teslimati
--     CALL afetnet.sp_teslimatimi_tamamla(<kendi teslimat id>);  -> CALISIR
--     CALL afetnet.sp_teslimatimi_tamamla(1);        -> HATA: size ait degil
--
--  rapor_kullanici ile:
--     SELECT * FROM afetnet.v_ilce_ozet;             -> CALISIR
--     SELECT * FROM afetnet.v_afetzede_maskeli;      -> HATA (kisi verisi yok)
-- =====================================================================
