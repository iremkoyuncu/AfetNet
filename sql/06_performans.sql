-- =====================================================================
--  AfetNet - 06_performans.sql : Sorgu performansi stratejileri
-- =====================================================================
--  Kullanilan stratejiler:
--   1) Dogru veri tipleri      : CHAR(11) TC, TINYINT kategori, ENUM durumlar,
--                                UNSIGNED anahtarlar (01_tablolar.sql)
--   2) Otomatik indexler       : PK + FK + UNIQUE alanlarda MySQL index olusturur
--   3) Bilesik (composite) index: en sik filtrelenen + siralanan kolonlar birlikte
--   4) Kapsayan (covering) index: sorgu tabloya hic gitmeden index'ten cevaplanir
--   5) Sargable sorgu          : index'li kolona fonksiyon uygulamamak
--   6) ANALYZE TABLE           : optimizer istatistiklerinin guncellenmesi
--   7) EXPLAIN / EXPLAIN ANALYZE ile once-sonra olcumu
--
--  Nasil okunur?  EXPLAIN ciktisinda:
--     type = ALL    -> tum tablo taranir (kotu)
--     type = ref / range -> index kullanilir (iyi)
--     rows          -> taranacagi tahmin edilen satir sayisi (az = iyi)
--     Extra = Using filesort -> sonuc ayrica siralaniyor (yavas)
--     Extra = Using index    -> covering index, tabloya gidilmedi (en iyi)
-- =====================================================================
USE afetnet;

-- Script tekrar calistirilabilsin diye: index varsa silen yardimci prosedur
DROP PROCEDURE IF EXISTS _index_sil;
DROP PROCEDURE IF EXISTS _index_ekle_yoksa;
DELIMITER $$
-- Not: Bilesik index ilk kolonu bir FK ise MySQL FK icin actigi tek kolonlu
-- index'i kaldirir. Bilesik index silinmeden once FK index'i geri eklenir.
CREATE PROCEDURE _index_ekle_yoksa(IN p_tablo VARCHAR(64), IN p_index VARCHAR(64), IN p_kolon VARCHAR(64))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.statistics
                    WHERE table_schema = DATABASE()
                      AND table_name   = p_tablo
                      AND index_name   = p_index) THEN
        SET @sql = CONCAT('CREATE INDEX ', p_index, ' ON ', p_tablo, ' (', p_kolon, ')');
        PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
END$$

CREATE PROCEDURE _index_sil(IN p_tablo VARCHAR(64), IN p_index VARCHAR(64))
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.statistics
                WHERE table_schema = DATABASE()
                  AND table_name   = p_tablo
                  AND index_name   = p_index) THEN
        SET @sql = CONCAT('DROP INDEX ', p_index, ' ON ', p_tablo);
        PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
END$$
DELIMITER ;

CALL _index_ekle_yoksa('bagis', 'fk_bagis_urun',    'urun_id');
CALL _index_ekle_yoksa('gorev', 'fk_gorev_gonullu', 'gonullu_id');
CALL _index_sil('ihtiyac_talebi', 'idx_talep_durum_tarih');
CALL _index_sil('afetzede',       'idx_afetzede_soyad_ad');
CALL _index_sil('bagis',          'idx_bagis_urun_skt');
CALL _index_sil('teslimat',       'idx_teslimat_durum');
CALL _index_sil('gorev',          'idx_gorev_gonullu_durum');

ANALYZE TABLE ihtiyac_talebi, afetzede, bagis, teslimat, gorev;

-- =====================================================================
--  BOLUM A : INDEX OLMADAN (ONCE)
-- =====================================================================

-- A1) Bekleyen talepler, en eskiden yeniye (uygulamanin en sik sorgusu)
EXPLAIN
SELECT talep_id, afetzede_id, urun_id, miktar, talep_tarihi
  FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
 ORDER BY talep_tarihi
 LIMIT 50;

-- A2) Saha gorevlisinin isimle afetzede aramasi
EXPLAIN
SELECT afetzede_id, ad, soyad, alan_id
  FROM afetzede
 WHERE soyad = 'Kaya' AND ad = 'Ahmet';

-- A3) Eslestirme prosedurunun bagis aramasi (urun + son kullanma sirasi)
EXPLAIN
SELECT bagis_id, kalan_miktar
  FROM bagis
 WHERE urun_id = 7 AND kalan_miktar > 0
 ORDER BY son_kullanma_tarihi;

-- A4) Yoldaki teslimatlar
EXPLAIN
SELECT COUNT(*) FROM teslimat WHERE durum = 'YOLDA';

-- A5) Gonullunun aktif gorev sayisi (gorev atama prosedurunde)
EXPLAIN
SELECT gonullu_id, COUNT(*)
  FROM gorev
 WHERE durum IN ('ATANDI', 'DEVAM')
 GROUP BY gonullu_id;

-- Gercek calisma suresi ile (MySQL 8.0.18+)
EXPLAIN ANALYZE
SELECT talep_id, afetzede_id, urun_id, miktar, talep_tarihi
  FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
 ORDER BY talep_tarihi
 LIMIT 50;

-- =====================================================================
--  BOLUM B : INDEXLERIN OLUSTURULMASI
-- =====================================================================

-- Bilesik index: once durum ile filtreler, sonra tarihe gore zaten sirali gelir
-- -> "Using filesort" kalkar
CREATE INDEX idx_talep_durum_tarih   ON ihtiyac_talebi (durum, talep_tarihi);

-- Soyad + ad aramasi (soyad daha secici oldugu icin once)
CREATE INDEX idx_afetzede_soyad_ad   ON afetzede (soyad, ad);

-- Eslestirmede FEFO sirasi: ayni urunun bagislari SKT sirasiyla index'te hazir
CREATE INDEX idx_bagis_urun_skt      ON bagis (urun_id, son_kullanma_tarihi);

-- Durum bazli sayim -> covering index (tabloya hic gidilmez)
CREATE INDEX idx_teslimat_durum      ON teslimat (durum);

-- Gonullu + durum -> gorev atamada en az yuklu gonullu hizli bulunur
CREATE INDEX idx_gorev_gonullu_durum ON gorev (gonullu_id, durum);

ANALYZE TABLE ihtiyac_talebi, afetzede, bagis, teslimat, gorev;

-- =====================================================================
--  BOLUM C : INDEX ILE (SONRA) - ayni sorgular
-- =====================================================================
EXPLAIN
SELECT talep_id, afetzede_id, urun_id, miktar, talep_tarihi
  FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
 ORDER BY talep_tarihi
 LIMIT 50;

EXPLAIN
SELECT afetzede_id, ad, soyad, alan_id
  FROM afetzede
 WHERE soyad = 'Kaya' AND ad = 'Ahmet';

EXPLAIN
SELECT bagis_id, kalan_miktar
  FROM bagis
 WHERE urun_id = 7 AND kalan_miktar > 0
 ORDER BY son_kullanma_tarihi;

EXPLAIN
SELECT COUNT(*) FROM teslimat WHERE durum = 'YOLDA';

EXPLAIN
SELECT gonullu_id, COUNT(*)
  FROM gorev
 WHERE durum IN ('ATANDI', 'DEVAM')
 GROUP BY gonullu_id;

EXPLAIN ANALYZE
SELECT talep_id, afetzede_id, urun_id, miktar, talep_tarihi
  FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
 ORDER BY talep_tarihi
 LIMIT 50;

-- =====================================================================
--  BOLUM D : SARGABLE SORGU (index'li kolona fonksiyon uygulama!)
--  "Son 24 saatte gelen bekleyen talepler"
-- =====================================================================

-- KOTU: talep_tarihi bir fonksiyonun icinde -> index'in tarih kismi kullanilamaz
EXPLAIN
SELECT COUNT(*) FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
   AND TIMESTAMPDIFF(HOUR, talep_tarihi, NOW()) < 24;

-- IYI: ayni sorgu aralik (range) olarak yazildi -> index tamamen kullanilir
EXPLAIN
SELECT COUNT(*) FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
   AND talep_tarihi > NOW() - INTERVAL 24 HOUR;

-- =====================================================================
--  Ozet: tablolardaki tum indexler
-- =====================================================================
SELECT table_name, index_name,
       GROUP_CONCAT(column_name ORDER BY seq_in_index) AS kolonlar,
       IF(non_unique = 0, 'UNIQUE', '') AS tekil
  FROM information_schema.statistics
 WHERE table_schema = 'afetnet'
 GROUP BY table_name, index_name, non_unique
 ORDER BY table_name, index_name;

DROP PROCEDURE IF EXISTS _index_sil;
DROP PROCEDURE IF EXISTS _index_ekle_yoksa;
