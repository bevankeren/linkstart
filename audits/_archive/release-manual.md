# Link Start Release • Panduan audit untuk edit manual

12 Desember 2026 · BeverlyHub / linkstart · Snapshot sebelum perbaikan · 12 modul + build + 3 lampiran log

**Mulai dari izin transaksi, bukan angka timing.** Satu bug klasifikasi ikut memengaruhi jual, restock, repair dan persediaan resep. Di sisi lain, lima HIT pada log terakhir semuanya memakai Greatsword, tetapi timer swing lokal bernilai nol di kelimanya. Tidak ada pembanding senjata lain maupun log dari Release Floor 2.

> Dokumen ini untuk mengedit `src/` secara manual. Tidak ada perubahan pada kode aplikasi, preset, atau bundle. Tidak ada transaksi, webhook, atau sesi game yang dijalankan. Nomor baris berlaku untuk snapshot ini; jika bergeser cari nama fungsi. Hasil yang diharapkan di bawah adalah **target pengujian**, bukan klaim sudah diperbaiki.

## 01 • Rute kerja

| Urutan | Kelompok | Lakukan dulu | Syarat selesai |
|---|---|---|---|
| 1 | BLD, CFG, PRIV | Amankan bundle dan preset. Pisahkan izin jual, beli dan kirim data. | Gagal build tidak merusak file; preset tidak menyimpan URL atau memberi izin baru. |
| 2 | INV, EQ, QST | Satukan definisi item terlindungi dan cadangan bahan. | Item berharga, bahan reservasi dan data tidak lengkap ditolak, termasuk saat Col kurang. |
| 3 | BZR, FSH | Periksa ulang keputusan sesudah ada jeda. | Tidak ada aksi kedua jika hasil pertama belum pasti. |
| 4 | SK, MEM, XP | Bedakan model slot dan hitung statistik dari snapshot yang konsisten. | Status terkunci dihormati, XP lintas level cocok dengan fixture. |
| 5 | TEL, BOSS, LIFE | Bedakan observasi, estimasi dan konfirmasi. | Tidak ada label sukses hanya karena aksi dijadwalkan atau target hilang. |
| 6 | Fitur baru | Tambahkan tampilan baca-saja sebelum pengelolaan Memories, Data, Guild atau Bank. | Perubahan karakter tidak membawa data karakter lama. |

**Bukti**: Uji = helper asli dijalankan dalam Lua terisolasi dengan input buatan; Statis = cabang dibaca di berkas; Data = perbandingan field literal; Log = hitungan ulang lampiran. P0 = berpotensi mengubah inventaris/izin tanpa keputusan yang sesuai, bukan bukti kerugian aktual. P1 = kesalahan fungsional atau statistik yang memengaruhi keputusan. P2 = kelengkapan dan pemeliharaan.

### Peta file

| Modul | Baris | Fokus review |
| --- | --- | --- |
| 01_core_state.lua | 3349 | Versi, default, lifecycle · CFG-02 / LIFE-01 |
| 02_action_loop.lua | 1010 | Model dan validasi skill · SK-01 |
| 03_anim_catalog.lua | 890 | Katalog, agregasi, ekspor · TEL-01–04 |
| 04_timing_runtime.lua | 3892 | State lokal dan interpretasi · TEL-02–04 |
| 05_target_progression.lua | 243 | Overlay dan pergantian kamera · LIFE-01 |
| 06_task_runner.lua | 4597 | Quest, gear, item, XP, boss · INV / EQ / XP / BOSS |
| 07_world_tasks.lua | 2647 | Fishing, alat, transaksi · FSH / BZR |
| 07b_taming_tasks.lua | 627 | Katalog taming dan fallback · LIFE-01 |
| 08_overlay_guards.lua | 1431 | HUD dan tampilan entitas · LIFE-01 |
| 09_hud_lifecycle.lua | 351 | Webhook dan perjalanan · PRIV-01 / LIFE-01 |
| 09_logo_asset.lua | 74 | Fallback logo · LIFE-01 |
| 10_ui_builder.lua | 1662 | Toggle, preset, label dan autoload · CFG / SK / PRIV |

File Release tanpa awalan ada di `ReplicatedStorage/Shared`, kecuali `HotbarState`, `Hotbar`, `BazaarClient` di `StarterPlayer/StarterPlayerScripts`. Nama file lokal tanpa awalan ada di `src`, selain `build.ps1`. Lokasi bukti tambahan: `audits/release-manual-evidence.json`. Jangan edit `main.lua` langsung.

## 02 • P0 — Izin, preset dan privasi

### CFG-01 · Auto Quest OFF masih bisa memulai percakapan — Statis

**Cari:** `01_core_state.lua:533`, `10_ui_builder.lua:40,646–657`, `06_task_runner.lua:779–820 QuestTrackerSync`.

Tracker menghitung quest aktif sekaligus mencoba berbicara saat quest siap, pemain dekat pemberi quest, dan **Auto Quest justru nonaktif**. Source menandainya sebagai perilaku background yang disengaja. Masalahnya bukan crash: satu sakelar tidak menjelaskan efek yang tersisa. Percakapan belum membuktikan reward diterima.

**Edit:** pertahankan perhitungan `activeCount/readyCount` sebagai fungsi baca-saja. Pisahkan izin tindakan latar belakang, default mati; saat sakelar utama mati batalkan tindakan tertunda dan kosongkan tujuan lama. **Tes:** quest siap + NPC dekat + semua aksi OFF → angka ready bertambah, tidak ada interaksi. Ulangi dengan dua quest pada NPC yang sama.

### CFG-02 · Opsi biaya diaktifkan dari beberapa tempat — Statis

| Opsi | Default / penulis berikutnya | Dampak yang perlu ditampilkan |
|---|---|---|
| Auto Sell | `01:549` false; `10:435–438` di bawah Restock | Repair juga membaca nilai ini di `06:2297–2314`. Menyembunyikan kontrol bukan mencabut izin. |
| Beli rod | `01:599` true; `10:1333,1429` | MultiFish memaksa true; konfigurasi startup dapat menimpa lagi. |
| Beli alat | `01:563` dan `10:46` true | `07:560–599` membedakan alat hanya bila data tersedia. Gagal baca bukan berarti tidak punya. |
| Poin & gear | `01:550` Smart; `06:3677–3679` | Saat Leveler berjalan, alokasi dan evaluasi gear ikut dipanggil. Memilih stat Off bukan mematikan evaluasi gear. |
| Webhook ikan | `01:608` true; `10:1337–1338` | MultiFish mengatur All Catches, lalu menyimpan autoload untuk All di `10:1353–1358`. |
| Preset | `10:1404–1411,1418–1463` | Autoload mendahului override. Dua hasil bisa berbeda walau memakai preset sama. |

**Edit:** buat `effectiveSettings` terpisah dari nilai tersimpan, dengan sumber nilai dan revisi. Selesaikan migrasi, tampilkan ringkasan, baru aktifkan opsi yang sudah disetujui. Izin sensitif jangan diwariskan antar akun. **Tes:** preset lawas true, startup tidak menyebut opsi, pengguna tidak menyetujui → transaksi tetap mati. Uji juga urutan kasus terbalik dan profil kosong.

### PRIV-01 · Tujuan webhook dan isi tidak selalu sama dengan yang diperkirakan — Statis

**Cari:** `07_world_tasks.lua:103–113,147–173,462–472,508–521`; `09_hud_lifecycle.lua:29–99`; `10_ui_builder.lua:873–893,1109–1112,1406`.

- URL kustom tidak valid bisa jatuh ke URL global; uji manual memilih string kustom nonkosong lebih dulu. Validator hanya memeriksa awalan. Gunakan satu validator bersama, HTTPS dan host/path yang disetujui persis. URL kustom invalid harus membatalkan, bukan memindahkan tujuan.
- `Hide Name` menutupi nama, bukan semua data. Payload ikan bisa memuat level, Col, stok, floor, sebagian ID sesi dan statistik. Alert khusus bisa menyebut semua orang. Buat pratinjau dengan field minimal dan izin mention terpisah.
- Dua input URL tidak tampak di `SetIgnoreIndexes`. Ini risiko persistensi, bukan bukti URL tersimpan. Gunakan string dummy untuk uji save → periksa konfigurasi baru dan migrasi lama. Jangan sertakan URL asli di log atau laporan.
- Pengembalian true berarti tugas sudah dibuat. UI mengatakan terkirim. Pisahkan `queued / delivered / failed / cancelled`; waktu tunggu yang diminta layanan melebihi batas lokal jangan dipersingkat. Tes dengan adapter palsu, bukan jaringan.

### BLD-01 · Build buruk menggantikan bundle yang valid — Uji

`build.ps1:30–35,258–271` menulis sebelum validasi. Pada salinan sementara, input `return true` valid, lalu `if true then` ditolak: `Unclosed 'if' opened at line 1`. Hash output sebelumnya **tidak** bertahan; file berisi input cacat.

**Edit:** susun kandidat di memori → validasi per file dan bundle → tulis sementara di direktori tujuan → ganti output sekali setelah sukses. Bersihkan file sementara jika gagal. **Tes:** verifikasi SHA-256 output tetap sama pada kegagalan validasi maupun kegagalan tulis. Pemeriksa blok bukan compiler Luau. Uji ini tidak memakai bundle kerja sebagai target.

## 03 • P0 — Inventaris dan perlindungan bahan

### INV-01 · Dua jalur yang membuat ikan bisa terjual — Uji

**Cari:** `06_task_runner.lua:1862–1963` (`NEVER_SELL_IDS`, `buildQuestKeepSet`, `isRawFishItem`, `isProtectedMaterial`), `1987–2046 getSafeSellables`, `2059–2082 sellAtShop`, `2190,2299`.

Ikan di data berjenis `Material` dengan ikon `fish`. Klasifikasi lama mengandalkan jenis, flag atau fragmen nama. Jalur kedua sengaja mengizinkan ikan saat estimasi Col tidak cukup. Walaupun klasifikasi dibetulkan, jalur kedua tetap dapat menjual ikan.

**Fixture:** satu UID, count=1, unequipped, tidak terkunci, tidak favorit, tanpa reservasi. Kolom “normal” berarti `allowRawFish=false`, “fallback” berarti true. “Ya” = masuk daftar kandidat, bukan terjual. Ini bukan default mengaktifkan Auto Sell. Kolom terakhir adalah dependensi dari 21 resep yang ditinjau, bukan semua resep game.

| ID | ItemData baris | Col | Normal | Fallback | Dependensi resep |
| --- | --- | --- | --- | --- | --- |
| SilverfinMinnow | 6807 | 2 | Tidak | Ya | — |
| LakePerch | 6818 | 5 | Tidak | Ya | — |
| RiverTrout | 6829 | 6 | Tidak | Ya | — |
| BlueCarp | 6840 | 18 | Tidak | Ya | — |
| LakePike | 6862 | 24 | Ya | Ya | BakedPike, BrewAnglersDraught |
| StoneLoach | 6873 | 4 | Ya | Ya | — |
| GreenTench | 6884 | 8 | Ya | Ya | — |
| Crayfish | 6895 | 3 | Ya | Ya | CrayfishBoil |
| BronzeBream | 6906 | 10 | Ya | Ya | PineSmokedBream |
| Mudskipper | 6917 | 8 | Ya | Ya | CatfishStew |
| SandCatfish | 6928 | 14 | Ya | Ya | CatfishStew |
| GrottoBlindfish | 6939 | 16 | Ya | Ya | FriedBlindfish |
| StormEel | 6950 | 40 | Tidak | Tidak | GlazedEel, BrewEelskinDraught |
| Mistfin | 6961 | 14 | Ya | Ya | MistfinSoup, BrewMistscaleDraught |
| SilverscaleSalmon | 6972 | 20 | Tidak | Ya | PlankSalmon |
| MossPike | 6983 | 28 | Ya | Ya | BrewMistscaleDraught |
| MistfallSturgeon | 6994 | 70 | Tidak | Tidak | SturgeonSteak |

- 10/13 ikan tambahan masuk jalur normal. Dalam seluruh 17 ikan berikon fish, fallback menerima 15. Dua yang tersisa terlindung oleh nilai jual. Jika masing-masing dijadikan tujuan quest aktif dalam mock, 0/17 lolos; pada count=2 juga 0/17.
- `buildQuestKeepSet` melindungi state active, ready dan available. Bila data quest belum ada, himpunan kosong tidak membedakan “belum tahu” dari “tidak perlu”. Jangan membentuk keputusan jual dari data yang belum siap.
- **Edit:** larang ikan mentah pada penjualan junk, baik saat estimasi, pemilihan maupun validasi terakhir. Gunakan klasifikasi katalog dan ikon; jangan menjadikan batas 35 Col bukti item tidak penting. Tinjau cabang `CharredMess`: pengecekan kind lebih awal bisa menolak Consumable sebelum pengecualian dibaca.

### INV-02 · Bahan nonikan juga berisiko — Uji + Data

Dari **23 input unik nonikan** untuk 21 resep pilihan, **13** masuk daftar kandidat pada fixture satu unit. Bila digabung dengan ikan, **18/21 resep** punya setidaknya satu bahan yang bisa menjadi kandidat. Ini tidak berarti 18 resep gagal atau semua bahan sebuah stack bisa terjual.

| Input nonikan yang lolos | Col | ItemData baris | Dibutuhkan oleh |
| --- | --- | --- | --- |
| AcaciaLog | 6 | 7253 | FriedBlindfish, ForgeSteelReelRod, CarveOxhornRod |
| AncientBark | 16 | 7127 | CarveWorldboughRod |
| BirchLog | 7 | 7242 | BakedPike |
| CowHorn | 24 | 5920 | CarveOxhornRod |
| ElderBark | 11 | 7138 | PlankSalmon, ForgeMoonwakeRod, ForgeSilverPickaxe, ForgeSilverWoodcutterAxe, CarveMistwoodRod |
| MistLeoPelt | 24 | 6074 | CarveWorldboughRod |
| Mistbell | 4 | 6761 | MistfinSoup |
| Moonleaf | 6 | 6772 | BrewMistscaleDraught |
| OakLog | 5 | 7231 | CarveOakRod |
| OxHide | 12 | 5843 | CarveOxhornRod |
| PineLog | 2 | 7220 | PineSmokedBream |
| SpiderSilk | 12 | 5964 | ForgeMoonwakeRod, CarveMistwoodRod |
| StormStinger | 14 | 5898 | ForgeStormcrown |

Contoh: satu `StormStinger` bernilai 14 Col tapi diperlukan untuk Stormcrown. Harga rendah tidak sama dengan junk. Pisahkan “bahan yang pernah dipakai resep” dari “bahan yang sedang direservasi”. Sediakan pilihan melindungi semua bahan atau daftar eksplisit junk; default konservatif saat data kosong.

### INV-03 · Kontrak keputusan tunggal yang disarankan

Pakai fungsi murni yang tidak mengakses jaringan. Tahap preview, estimasi, serta pengecekan ulang harus menghasilkan keputusan sama untuk snapshot sama. Jangan menyimpan referensi tabel item yang masih dapat berubah sebagai bukti keadaan sebelumnya.

```lua
-- Contoh kebijakan lokal, bukan kode transaksi. Input dinormalisasi dahulu.
local function reviewJunk(x, policy)
    if not policy.ready or policy.allowJunk ~= true then return false, "NO_CONSENT" end
    if not x.uid or not x.known or x.count ~= 1 then return false, "UNKNOWN_OR_STACK" end
    if x.equipped ~= false or x.locked or x.favorite or x.bound then return false, "PROTECTED" end
    if x.fish or x.memory or x.gear or x.reserved then return false, "RESERVED" end
    if not policy.junkIds[x.id] or not x.sell or x.sell <= 0 or x.sell > 35 then
        return false, "NOT_CONFIRMED_JUNK"
    end
    return true, "OK"
end
```

`known` harus berarti semua field wajib berhasil dibaca, bukan sekadar punya ID. Jika count/qty berselisih, unit tidak diketahui atau snapshot sudah berubah, tolak. Jangan menghapus pemeriksaan lama terhadap equipped, rarity, item penyembuh, quest atau larangan eksplisit. Contoh ini mengasumsikan tipe sudah divalidasi.

**Masalah konfirmasi:** `06:2083–2109` sudah memeriksa UID hilang + Col naik sebelum menambah `soldStacks`. Namun hasil akhir memakai `earned > 0`. Col dari reward lain saat UID tetap ada bisa memberi hasil true walau nol penjualan terkonfirmasi. **Tes:** simulasi Col +100 dari quest, UID masih ada → `confirmed=0`, jangan laporkan penjualan.

### EQ-01 · Z tier harus diperiksa sebelum penilaian skor — Statis

`06:1249–1331 tryAutoEquipBetterGear` memakai level, durabilitas, skor, jenis dan slot. Kandidat yang lebih kuat dapat terpilih tanpa keputusan terpisah soal barang terbatas. Notifikasi “Equipped” tidak menunggu perubahan slot. `BankConfig.luau:8–38` membedakan tier tabel dari tier instance; `WeaponTiers.luau:542–575` juga memeriksa data instance. Mengandalkan `def.tier` saja tidak memadai.

**Edit:** status tier Z, konflik tier dan tier tak dikenal → manual saja. Simpan UID slot sebelum/sesudah; jangan mengumumkan sukses ketika slot tidak berubah. **Tes:** item Z di tabel tapi tier instance kosong; kebalikannya; locked; rusak; berbeda jenis; slot berubah saat preview. Menurut changelog, risiko jatuh 5% berlaku untuk senjata Z yang dipakai, bukan semua item yang ada di tas.

| ID | Baris lama → baru | Perbedaan literal |
| --- | --- | --- |
| Kurenai | 1124 → 1113 | weaponType: Katana → Greatsword, power: 1.56 → 1.57, durability: 480 → 520 |
| Sandduster | 1687 → 1678 | level: 15 → 20, power: 1.71 → 1.84, sell: 520 → 800, durability: 600 → 680 |
| Skyduster | 960 → 942 | level: 6 → 20, power: 1.53 → 1.84, sell: 360 → 800, durability: 550 → 680 |
| Stormcrown | 1794 → 1774 | level: 18 → 15, power: 1.8 → 1.63 |

Termasuk daftar tinjau manual Z: Skyduster, Sandduster, Lordsplitter, Kurenai dan Kingsmaul. Keempat baris di atas hanya perubahan field yang dibandingkan, bukan daftar lengkap perubahan tier/drop. Kurenai menjadi Greatsword; periksa preset berbasis tipe lama. Stormcrown beralih ke forge, lihat daftar resep.

### INV-04 · Slot terpakai berbeda dari kemampuan menerima drop — Statis

`06:3651–3662` menggunakan panjang daftar dan hanya berjalan di Auto Leveler. `BagSpace.luau:10–35, after, fits` mengecualikan Familiar dan Mount. `ProgressionConfig.luau:559–566` membatasi 120. Gunakan dua hasil: `usedSlots` dan `canReceive(incoming)`, bukan satu boolean. Tampilkan peringatan lintas aktivitas, sekali saat ambang dilewati, tanpa menjual apa pun.

| Input | Hasil yang diharapkan |
|---|---|
| 118 stack biasa + 2 mount + 1 familiar | 118/120 |
| 120 slot; stack A 98/99; masuk 1 A | 120/120, masih muat jika stack kompatibel |
| Kondisi sama; masuk 2 A atau 1 item jenis baru | Butuh slot baru; jangan anggap aman |
| Definisi item tidak ada | Hitung konservatif; jangan klaim bisa menerima |

## 04 • P0 — Bazaar dan transaksi tertunda

### BZR-01 · Validasi gagal masih menghasilkan kandidat — Uji

`07_world_tasks.lua:1225–1268 getEligibleBazaarOreStacks`. Bila pemeriksa kelayakan tidak tersedia atau melempar error, variabel alasan tetap kosong. Cabang berikut mengartikannya sebagai boleh. Bedakan tiga keadaan: diperbolehkan, ditolak, dan tidak bisa diperiksa. Hanya yang pertama boleh masuk preview siap jual.

Fixture: ore A sebanyak 15, B sebanyak 1, kedua ID dipilih dan termasuk whitelist. Ambang 15 per jenis.

| Pemeriksa | Sekarang: jumlah stack | Target |
|---|---:|---:|
| Tidak ada | 1 | 0 |
| Error | 1 | 0 |
| Menolak | 0 | 0 |
| Sukses tanpa larangan | 1 | 1 |
| Manual, pemeriksa sukses | 2 | 2 hanya jika keduanya tetap dipilih |

**Koreksi:** filter kedua benar-benar memisahkan jenis ore. A tidak memaksa B ikut terpilih pada mode biasa. Tombol manual memang mengabaikan ambang sesuai tooltip di `10:777–790`. Jangan hilangkan pengecekan barang toko dalam `BazaarConfig:100–135`.

### BZR-02 · UID yang sama belum tentu berarti keputusan masih berlaku — Statis

`07:1270–1348 runBazaarOreSell / stillHasUid` menyusun daftar sebelum perjalanan dan pemutakhiran harga. Setelah jeda, UID cukup untuk melanjutkan tanpa mengecek ulang seluruh syarat.

**Edit:** snapshot nilai primitif `uid,id,count,locked,mark,favorite,selected,revision`. Setelah jeda, baca ulang dan bandingkan. Batalkan bila barang dikunci, dipindah, jumlah turun, aturan toko berubah, pilihan dicabut, harga berubah melampaui persetujuan, atau data tidak tersedia. **Tes:** A tetap UID sama tetapi 15 → 3, lalu A tetap 15 tetapi locked → dua-duanya harus batal.

### BZR-03 · Batas per unit dan biaya — Data + Statis

`07:1311–1348,1362–1370` mengambil `MinPrice=1`. `BazaarClient:3171–3201` memasang `MinListPrice` di input harga, kemudian mengalikan nilai input dengan jumlah. Jadi bukti UI mendukung **minimum 300 per unit**, bukan minimum total. Hasil dekompilasi variabel kuantitas tidak sempurna; ini bukan pembuktian enforcement server. `BazaarConfig:5–6,174–181` memberi biaya `max(25, ceil(bruto × 0,03))`.

| Harga × jumlah | Bruto | Biaya | Bruto − biaya jika seluruhnya laku |
|---|---:|---:|---:|
| 150 × 2 | 300 | — | Tolak: unit di bawah minimum UI |
| 300 × 1 | 300 | 25 | 275 |
| 300 × 3 | 900 | 27 | 873 |
| 301 × 3 | 903 | 28 | 875 |

**Edit:** tampilkan harga per unit, jumlah, bruto, biaya dan proyeksi bersih secara terpisah. Jika harga usulan di bawah batas, minta keputusan baru, jangan diam-diam menaikkan harga. `totalListedCol` adalah nilai listing, bukan saldo hasil penjualan. Jangan menagih biaya dua kali di tampilan.

### BZR-04 · Harga segar tidak berarti slot listing segar — Statis

`07:1167–1223 refreshBazaarPrices` masih bisa mengembalikan sukses ketika data harga terbaca tetapi daftar milik sendiri gagal. Status dapat menjadi Ready dengan kapasitas lama. Ada refresh berkala dan refresh saat tindakan. Pisahkan `pricesFresh` dan `slotsFresh` beserta tanggal/revisi; penulisan hasil lama yang datang belakangan tidak boleh menimpa hasil baru. **Tes:** harga sukses + slot timeout → harga boleh tampil, kapasitas tidak diketahui. Data gagal bukan nol listing.

## 05 • P1 — Fishing, crafting dan quest

### FSH-01 · Rod baru dan inventaris belum siap — Uji + Statis

`07:1810–1820 findRodUidInInv`, `2216–2296`, `2538–2549`. Pencarian UID dan pemeriksaan held hanya mengenali FishingRod. Satu rod per fixture menghasilkan:

| ID | ItemData baris | Luck | Terdeteksi jika satu-satunya rod |
| --- | --- | --- | --- |
| WorldboughRod | 7608 | 18 | Tidak |
| MoonwakeRod | 7598 | 15 | Tidak |
| MistwoodRod | 7578 | 12 | Tidak |
| OxhornRod | 7588 | 10 | Tidak |
| SteelReelRod | 7568 | 8 | Tidak |
| OakRod | 7558 | 4 | Tidak |
| FishingRod | 7547 | 0 | Ya |

`LifeSkillData:3602–3624` memuat keluarga rod. Buat hasil baca `loading / unknown / none / owned / held`. Bila UID belum terisi, inventory sedang berpindah atau alat valid sudah dipegang, jangan menyarankan pembelian. Pastikan keputusan sebelumnya batal jika status berubah selama perjalanan. Angka 150 Col berasal dari definisi rod dasar, bukan harga semua rod. **Tes:** dua rod berbeda, rod terpilih manual, item tanpa UID, data kosong belum siap, dan pembelian dinonaktifkan saat menunggu.

### FSH-02 · Selesai menunggu dianggap sukses memasak — Statis

`07:1975–1984,2023–2064 cookBatch` hanya merencanakan trout, perch, minnow dan carp. Hasil panggilan tidak diperiksa dan sesudah timeout sekitar 3,2 detik fungsi tetap true. Loop induk dapat mencoba lagi sampai batas 16 putaran. Angka ini batas kode, bukan bukti 16 transaksi terjadi.

**Edit:** setelah satu percobaan, hasil bisa `failed / pending / confirmed / unknown`. Bila input tidak berkurang atau output belum jelas, hentikan batch. Perubahan input saja juga bisa berasal dari tugas lain. Gunakan satu reservasi bersama jual, quest dan masak. **Tes:** input dan output tetap, input berkurang karena quest, ada hasil terlambat, dan profil berganti selama proses.

### QST-01 · Sembilan quest dan persaingan bahan — Data

Kolom **Fishing** diambil dari ringkasan quest, berbeda dari level karakter. Angka XP/Col adalah nilai dasar literal. Enam dari sembilan bahan quest dapat masuk filter jual normal bila belum terreservasi. Jangan menyimpulkan seluruh sembilan quest tidak didukung: ada pembaca quest umum di `06`; jalur spesifik `07:2076–2190` hanya merujuk JoesSupper dan FreshBait.

| ID : baris | Giver | Lv / Fishing | Syarat quest | Input | XP / Col | Kandidat jual |
| --- | --- | --- | --- | --- | --- | --- |
| PikeBait:401 | FishermanJoe | 3 / 10 | JoesSupper | 4× StoneLoach | 300 / 60 | Ya |
| CrayfishForThePot:412 | FishermanJoe | 4 / 20 | JoesSupper | 6× Crayfish | 650 / 110 | Ya |
| JoesPike:423 | FishermanJoe | 6 / 40 | PikeBait | 1× LakePike | 1800 / 260 | Ya |
| WhiskersInTheWaterhole:1657 | F2Kenrick | 16 / 55 | TroutFromTheCanyon | 2× SandCatfish | 11500 / 1470 | Ya |
| BlindInTheGrotto:1668 | F2Kenrick | 18 / 65 | WhiskersInTheWaterhole | 3× GrottoBlindfish | 15000 / 1920 | Ya |
| TheEelInTheStorm:1679 | F2Kenrick | 20 / 80 | BlindInTheGrotto | 1× StormEel | 17000 / 2200 | Tidak |
| MistfinForTheSmokehouse:3109 | LakesideFisher | 22 / 90 | SmokedTroutForDessel | 5× Mistfin | 14500 / 1850 | Ya |
| SalmonForTheInn:3120 | LakesideFisher | 25 / 100 | MistfinForTheSmokehouse | 2× SilverscaleSalmon | 22400 / 2870 | Tidak |
| SturgeonFromTheMist:3131 | LakesideFisher | 28 / 120 | SalmonForTheInn | 1× MistfallSturgeon | 32000 / 4090 | Tidak |

**Kasus Floor 2:** dua SandCatfish untuk WhiskersInTheWaterhole dan satu untuk CatfishStew berarti perlu tiga untuk kedua kebutuhan. Tiga GrottoBlindfish habis untuk satu FriedBlindfish atau satu BlindInTheGrotto; perlu enam untuk keduanya. Satu StormEel dibutuhkan TheEelInTheStorm, GlazedEel dan EelskinDraught secara terpisah. Prioritaskan reservasi eksplisit, bukan urutan tugas. `available` belum tentu quest yang dipilih pemain.

### FSH-03 · Matriks 21 resep untuk verifikasi manual

Sumber `LifeSkillData.luau`. Kolom terakhir menunjukkan apakah **minimal satu** input dalam mock satu unit lolos filter junk normal. Nama resep bukan ID hasil dalam semua kasus. Angka sesudah disiplin adalah proficiency, bukan level karakter.

| Resep : baris | Disiplin | Input satu resep | Ada risiko |
| --- | --- | --- | --- |
| CrayfishBoil:174 | Cooking 22 | 4× Crayfish + 1× Marigold | Ya |
| PineSmokedBream:184 | Cooking 28 | 1× BronzeBream + 1× PineLog | Ya |
| BakedPike:319 | Cooking 42 | 1× LakePike + 1× BirchLog | Ya |
| CatfishStew:333 | Cooking 55 | 1× SandCatfish + 2× Mudskipper + 1× Aloe | Ya |
| FriedBlindfish:345 | Cooking 65 | 3× GrottoBlindfish + 1× AcaciaLog | Ya |
| GlazedEel:356 | Cooking 80 | 1× StormEel + 1× AcaciaGum | Tidak |
| MistfinSoup:368 | Cooking 90 | 2× Mistfin + 1× Mistbell | Ya |
| PlankSalmon:380 | Cooking 100 | 1× SilverscaleSalmon + 1× ElderBark | Ya |
| SturgeonSteak:392 | Cooking 120 | 1× MistfallSturgeon + 1× TreeSap | Tidak |
| BrewAnglersDraught:718 | Alchemy 40 | 1× LakePike + 2× Marigold | Ya |
| BrewEelskinDraught:729 | Alchemy 78 | 1× StormEel + 2× Aloe | Tidak |
| BrewMistscaleDraught:745 | Alchemy 108 | 1× MossPike + 1× Mistfin + 1× Moonleaf | Ya |
| ForgeMoonwakeRod:1021 | Smithing 105 | 3× SilverIngot + 2× SpiderSilk + 2× ElderBark | Ya |
| ForgeSteelReelRod:1037 | Smithing 60 | 2× SteelIngot + 1× RedsteelIngot + 2× AcaciaLog | Ya |
| ForgeStormcrown:1449 | Smithing 85 | 6× StormsteelIngot + 5× StormStinger | Ya |
| ForgeSilverPickaxe:1469 | Smithing 95 | 3× SilverIngot + 2× ElderBark | Ya |
| ForgeSilverWoodcutterAxe:1480 | Smithing 95 | 3× SilverIngot + 2× ElderBark | Ya |
| CarveOakRod:2555 | Woodworking 30 | 3× OakLog + 1× IronIngot | Ya |
| CarveOxhornRod:2569 | Woodworking 75 | 5× AcaciaLog + 2× CowHorn + 1× OxHide | Ya |
| CarveWorldboughRod:2586 | Woodworking 115 | 4× AncientBark + 2× ElderHeartwood + 1× MistLeoPelt + 1× SilverIngot | Ya |
| CarveMistwoodRod:2602 | Woodworking 100 | 4× ElderBark + 1× SilverIngot + 2× SpiderSilk | Ya |

`07:560–579` sudah mencoba `bestTool` yang mendukung Silver melalui `LifeSkillData:3699–3730`. Jadi “tidak mengenali alat Silver sama sekali” tidak tepat. Namun daftar perencanaan forge di `07:1384–1434` masih berfokus pada Steel Pickaxe. Jangan asumsikan pemain perlu membuat Steel saat sudah memiliki Silver. Pada kegagalan katalog, status alat semestinya tidak diketahui, bukan langsung hilang.

**Cakupan ikan:** `07:428` mendefinisikan rare sebagai BlueCarp, bukan semua jenis yang langka menurut deskripsi. Tooltip `10:863` memang menyebut Blue Carp. Ubah label agar akurat atau gunakan kategori yang disepakati. Jangan menebak rarity dari harga. ColPouch tercatat Material, sell 45; bukan bukti saldo Col bertambah otomatis.

## 06 • P1 — Skills, Memories, karakter dan XP

### SK-01 · Isi hotbar bukan hak pakai — Uji

`02_action_loop.lua:393–403 readOpenSkill` memeriksa `sk.skillOpen` pada objek. `HotbarState:60–69,160–214` mendeklarasikan pembaca dan validator di tingkat modul. Mock berisi skill valid tanpa metode objek dan validator modul mengembalikan false: helper lokal masih mengembalikan skill. Tes lama hanya mencakup error pada objek.

**Kontrak untuk model UI:** bedakan `empty / locked / unknown / available`. Ketiadaan metode, error atau data karakter belum selesai bukan true. Penolakan eksplisit mengalahkan status lain. Jangan menyimpulkan hasil server dari nilai lokal. Cabang Memories pada hasil dekompilasi memiliki assignment lokal yang tidak tersambung; jangan salin kode tersebut sebagai implementasi.

| Dimensi | Release | Source lokal | Kasus uji |
|---|---|---|---|
| Posisi hotbar | 12 termasuk - dan = | `02:478–486` dan `10:347` berhenti di 6 | Posisi 12 terisi, 7 kosong; jangan relabel posisi 12 sebagai slot skill ke-12 |
| Slot skill terbuka | 1/10/20/30/40 → 1–5 | Default pilihan 1–5 di `01:471` bukan bukti unlock | Lv.9/10/39/40 → 1/2/4/5 |
| Slot weapon memory | 6 per jenis | Belum ada pengelola loadout khusus | 6 Memory tidak berarti 6 skill boleh dipakai |
| Prioritas vs pilihan | Urutan dan pilihan adalah dua hal | `02:478–496` menambahkan slot sisa dan punya jalur allowAllSlots | Pilihan kosong tidak boleh diam-diam diartikan semua oleh UI |
| Kategori senjata | SkillType, WeaponType, family | `02:472,509` membandingkan teks langsung | Tampilkan jenis efektif, label kelompok dan status tak diketahui secara terpisah |

`SkillFits:22–34,40–68,86–100` membedakan tipe efektif, kecocokan kelompok dan proficiency. Heavy mencakup Greatsword/Greathammer, Medium mencakup OneHandedSword/Katana/Spear, Any mengecualikan DualBlades. Enam entri kategori bersama ada di tabel. Pemetaan proficiency Greathammer ke Greatsword tidak berarti semua skill kedua tipe identik.

### SK-02 · Skill lama yang berubah

| ID | Jenis | Proficiency lama → baru | Baris lama → baru |
| --- | --- | --- | --- |
| AccelRaid | Dagger | 550 → 260 | 876 → 1382 |
| DancingSpear | Spear | 300 → 260 | 764 → 1278 |
| FadEdge | Dagger | 250 → 170 | 860 → 1357 |
| FatalThrust | Spear | 600 → 360 | 780 → 1298 |
| Gengetsu | Katana | 450 → 280 | 652 → 1192 |
| Hiougi | Katana | 280 → 180 | 636 → 1170 |
| Maelstrom | Greatsword | 0 → 800 | 522 → 591 |
| Skybreaker | Greatsword | 0 → 600 | 557 → 623 |
| StarSplash | Rapier | 600 → 450 | 317 → 280 |
| Tempest | Greatsword | 500 → 330 | 505 → 548 |
| Tsumujiguruma | Katana | 700 → 380 | 686 → 1211 |

**Khusus Greatsword:** Tempest, Maelstrom dan Skybreaker berubah pada field proficiency. Ini bukan bukti perubahan durasi recovery, jendela parry, atau penyebab HIT. Jangan gunakan proficiency sebagai satu-satunya syarat saat Memories berlaku.

### SK-03 · 22 ID tambahan pada katalog literal

| ID | Jenis | Proficiency | bossSkill=true | SkillData baris |
| --- | --- | --- | --- | --- |
| Oblique | Rapier | 150 | Tidak | 212 |
| ShootingStar | Rapier | 350 | Tidak | 251 |
| EnGarde | Rapier | 650 | Tidak | 310 |
| MothersRosario | Rapier | 900 | Tidak | 366 |
| Stonespray | Greathammer | 0 | Tidak | 650 |
| Aftershock | Greathammer | 90 | Tidak | 673 |
| BatteringRam | Greathammer | 170 | Tidak | 693 |
| Anvil | Greathammer | 250 | Tidak | 715 |
| Upthrust | Greathammer | 330 | Tidak | 745 |
| Recoil | Greathammer | 420 | Tidak | 766 |
| Earthdrum | Greathammer | 800 | Tidak | 844 |
| BucklerBreaker | Heavy | 1000 | Ya | 870 |
| LordsCleave | Heavy | 1000 | Ya | 926 |
| Thunderfall | Any | 1000 | Ya | 973 |
| StormCall | Any | 1000 | Ya | 1028 |
| LordsRush | Katana | 1000 | Ya | 1055 |
| NeriusLunge | Medium | 1000 | Ya | 1082 |
| NeriusSkewer | Medium | 1000 | Ya | 1106 |
| TriPierce | Dagger | 350 | Tidak | 1406 |
| CrossEdge | Dagger | 450 | Tidak | 1430 |
| ShadowStitch | Dagger | 650 | Tidak | 1453 |
| MirageFang | Dagger | 900 | Tidak | 1481 |

`SkillData:1509–1591` memiliki dua cabang: jalur Memories mengatur warna, sedangkan jalur lain menghapus entri tertentu dan menata ulang data. Terdapat 15 ID tambahan biasa dan 7 yang bertanda bossSkill di snapshot. Ini menjelaskan mengapa hitungan literal tidak sama dengan jumlah yang terlihat di setiap karakter. Tidak cukup bukti untuk menyebut angka 25+ pada changelog keliru.

### MEM-01 · Bentuk data minimum untuk halaman baca-saja

`MemoryData:829–839,1745–1754,1911–1921` dan changelog. Pisahkan identitas karakter, loadout A/B/C, kelompok slot, jenis senjata, ID Memory, rank, strain, jumlah duplikat, status diketahui dan sumber data. Jangan satukan item di tas dengan yang sudah dipelajari atau dipasang.

- 8 general + party + utility, 6 per jenis senjata, 5 skill. Kapasitas general 9 + level; weapon 5 + floor(proficiency/20). Cek Lv.1 dan 40 → 10 dan 49; proficiency 19/20 → 5/6.
- Bedakan batas rank menurut floor yang pernah dicapai dari ceiling rarity. `MAX_RANK=20` bukan hak rank 20 pada Floor 2. Innate setiap 5 poin, stat skill 25/50/75, Mastery 100. Tampilkan angka yang masih dibutuhkan, jangan menjanjikan Mastery dari cap saja.
- Simulasikan 1/2/3/4 bagian untuk set Illfang, Asterius dan Nerius. Uji dua profil dengan ID Memory sama dan loadout berbeda. Pengelolaan rank, pengeluaran duplikat dan belanja Data masih di luar cakupan validasi saat ini.

### XP-01 · Naik beberapa level dalam satu snapshot — Uji

`06:2428–2452 syncXpTelemetry` menambahkan sisa XP pertama dan XP akhir tetapi melewatkan level penuh di tengah. Uji helper asli Lv.1 XP 0 → Lv.3 XP 0 mencatat **144**, seharusnya **720**. `ProgressionConfig:5–7,248` memberi 144 × level² dan cap 40.

```lua
-- Nilai acuan offline. Panggil hanya untuk snapshot lengkap dari karakter yang sama.
local function xpAt(level, xp)
    assert(level >= 1 and level <= 40 and level % 1 == 0)
    assert(xp >= 0)
    local n = level - 1
    return 24 * n * (n + 1) * (2 * n + 1) + xp
end
assert(xpAt(3, 0) - xpAt(1, 0) == 720)
assert(xpAt(3, 20) - xpAt(1, 100) == 640)
```

**Edit:** gabungkan perubahan Level/XP dalam satu snapshot stabil. Jangan menghitung ulang saat kedua callback datang terpisah. Contoh Lv.1 XP 100 → Lv.2 XP 20 harus memberi +64, baik Level maupun XP yang tiba dahulu. Pisahkan XP bersih dari XP yang diperoleh, reset baseline ketika slot/wipe berganti. Bedakan cap dari XP tidak tersedia. `xpPerHour` hanya diperbarui saat event: sesudah periode idle, hitung ulang laju untuk tampilan memakai waktu aktif.

### XP-02 · Rencana stat bukan jaminan mencapai target

`06:2487–2553` sudah membaca batas per trait. `StatData:111–120,157–185` mendeklarasikan 2 poin per level, 75 biasa, 100 terkait trait, bonus Jack setiap 10 level. Dengan rumus literal, level 40 memberi 80 poin dasar atau 100 untuk Jack dengan bonus, sebelum sumber lain. Warrior dengan nol awal dan 80 poin mengikuti urutan 50 Prowess, 25 Agility, lalu 5 Prowess. Target 100 dalam rencana tidak otomatis tercapai. Tampilan sebaiknya menunjukkan sisa kebutuhan per milestone dan menolak rencana otomatis saat profil belum lengkap.

**XP cerita:** nilai 20k dan 55k sudah tertulis di kedua ekspor untuk TheFirstFloor dan TheSecondFloor. Nilai finale 210k ada di Release `QuestData:2287,2303,2407`. Cabang alternatif `QuestData:3570 hingga akhir` memuat fallback lama. Bedakan “tercantum di file”, “aktif untuk karakter” dan “reward diterima”.

## 07 • Floor 2, Greatsword dan kualitas telemetri

### TEL-01 · Apa yang betul-betul terlihat

Tiga lampiran JSON dari 11 Desember 2026 memakai PlaceId `79696697291467`, versi **2504**, bukan bukti performa sesudah Release. Tabel dihitung dari baris yang tersimpan, bukan statistik sesi. Aksi = DEF_BLK + DEF_DDG. Hasil = parry, block, evade/perfect dodge atau hit. FEINT_PARRY adalah event terpisah. Angka P/B/E/H sudah dikelompokkan.

| Waktu / skema | Seq | Baris | Aksi | Hasil | P/B/E/H | Estimasi / tanpa pasangan |
| --- | --- | --- | --- | --- | --- | --- |
| 18:52:53 / legacy | 487–686 | 200 | 110 | 86 | 66/0/7/13 | n/a |
| 19:03:28 / 2 | 1–48 | 48 | 29 | 15 | 5/0/2/8 | 10 / 5 |
| 19:18:35 / 3 | 1–63 | 63 | 32 | 25 | 13/2/5/5 | 24 / 1 |

**Jangan membagi parry dengan jumlah aksi lalu menyebutnya akurasi.** Di v3 ada 32 aksi, 25 hasil, 6 FEINT_PARRY = 63 baris. Dari 25 hasil, 24 punya pasangan estimasi unik, satu HIT tidak. Jadi 96% adalah **cakupan pencocokan**, bukan persentase keberhasilan. Legacy memiliki seq 487–686; stats.hit 67 untuk sesi tetapi hanya 13 HIT terlihat. Tidak ada alasan menyatukan ketiga sesi sebagai satu sampel.

### TEL-02 · Lima HIT v3, satu per satu

| Seq | Aksi seq | Label estimasi | Delta ms | Move terakhir | Swing sebelum / event ms | Block lokal | Frame ms | Stall / usia ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 4 | 3 | Ram | 477 | m1 | 0 / 0 | Tidak | 14 | — |
| 29 | 28 | Pinch#1 | 154 | m1 | 0 / 0 | Ya | 16 | — |
| 37 | 36 | Ram | 230 | skill | 0 / 0 | Ya | 13 | — |
| 43 | 42 | Ram | 343 | m1 | 0 / 0 | Ya | 14 | — |
| 44 | — | unmatched | — | m1 | — / 0 | Tidak | 18 | 923 / 118 |

- Seluruh 25 hasil v3 tercatat dengan Greatsword; tidak ada kelompok pembanding. Empat HIT punya aksi pasangan dan `swingWaitMs=0` sebelum aksi; semua lima juga nol saat outcome. Timer positif justru muncul pada dua PARRY dan satu PERFECT_DODGE. Ini melemahkan dugaan “semua HIT karena swing”, tetapi timer lokal bukan bukti recovery server.
- Tiga HIT mencatat `localBlock=true`. Itu status lokal, bukan konfirmasi block diterima. Seq 44 memiliki stall 923 ms yang tercatat 118 ms sebelumnya meski frame saat event 18 ms. Satu PARRY juga punya konteks stall. Keduanya belum cukup untuk menyimpulkan penyebab.
- Semua 311 baris dari tiga lampiran memiliki animId "-" atau kosong. Tidak bisa mengaitkan satu animasi skill ke kegagalan secara pasti. `attack` pada hasil adalah label dari aksi yang dipasangkan, bukan ID serangan tervalidasi.
- Contoh inline 18:58:43 di chat **tidak** masuk tiga file. Dua HIT berlabel RearUp serta satu HIT Pinch#2 dekat frame 594 ms diikuti PARRY tanpa pasangan. Jangan hitung pasangan terakhir sebagai dua kegagalan independen tanpa identitas kejadian.

### TEL-03 · Perubahan data dan tampilan yang layak dibuat

| Sumber | Apa yang hilang | Rekomendasi dan pengujian |
|---|---|---|
| `03:92–110 matchOutcome` | Saat ambigu, semua kandidat cocok dikeluarkan sebelum hasil ambiguous dikembalikan. | Catat jumlah kandidat dan alasan ketidakpastian untuk analisis. Dua aksi lalu dua hasil tidak boleh menciptakan dua atribusi pasti. |
| `03:114–143` | SKIP dibuang sebelum penghitung bila logging mati. `skip=0` bukan bukti tidak ada skip. | Pisahkan jumlah teramati dari jumlah baris yang disimpan. Laporkan “tidak dicatat” jika tidak ada counter independen. |
| `03:145–183`, `10:596–597` | recording=false menonaktifkan snapshot state, bukan seluruh log. | Label UI snapshots sudah sesuai; jangan menjanjikan log kosong. Uji state absen tetapi count tetap ada. |
| `03:210–231 exportLogsJSON` | Label game tetap LinkStartBeta; settingsAtExport bukan riwayat; gagal encode menjadi objek kosong. | Simpan build, floor, versi, waktu beserta zona, sesi anonim dan configRevision. Tampilkan kegagalan encode dengan jelas dan pertahankan hasil valid terakhir. |
| `03:126–138,200–208` | Stats sesi dan ring buffer berbeda cakupan. | Ekspor sessionStats dan retainedStats, firstSeq, lastSeq, dropped. Hapus pending saat reset. Uji buffer penuh dan reset berurutan. |
| `04:170–190,1347–1357` | Event dan beforeAction adalah dua pengamatan lokal. | Pisahkan waktu rekam, waktu penempatan pasangan, jenis sampel, label sumber, dan missingReason. Jangan mengubah unknown menjadi 0. |

**Contoh kontrak agregat untuk viewer offline** (target skema, bukan file yang sudah diekspor):

```json
{"schemaVersion":4,"sample":"retained","floor":2,"placeVersion":2504,
 "rows":63,"actions":32,"otherEvents":6,"outcomes":25,
 "matches":{"estimated":24,"ambiguous":0,"unmatched":1},
 "result":{"parry":13,"block":2,"evade":5,"hit":5},
 "serverRecoveryKnown":false,"animationCoverage":0}
```

### TEL-04 · Deathblow berubah makna, bukan sekadar angka

Di dua `MobData` terdapat sembilan deklarasi literal `deathblow` per file. Ekspor lama berisi 200/260/300/340. Release memiliki **1× nilai 1, 5× nilai 2, 3× nilai 3**. Changelog menjelaskan jumlah kontribusi pemain dan Iron Guard dihitung dua. Jangan membaca angka baru sebagai milidetik. Ini jumlah deklarasi, bukan jumlah boss atau move unik.

`03_anim_catalog.lua:559,595,609` sudah menyimpan angka dan boolean di katalog. Sebagian representasi berikutnya di `04:986–1026,1561,1712,2185–2212` hanya membawa boolean. Keluaran telemetry `03:145–170` tidak mencantumkan kebutuhan ataupun kontribusi tim. Untuk laporan, pisahkan `requiredContributors`, `observedContributors` dan hasil lokal. Nilai tidak diketahui harus tetap kosong. Jangan menandai HIT sebagai salah timing hanya karena syarat tim belum terobservasi.

### TEL-05 · Cakupan Floor 2, bukan sertifikasi hitbox

Dari dua file didapat 88 ID entitas bernama dengan maxHealth. Field dasar level, maxHealth, XP, Col dan posture yang muncul di kedua data tidak menunjukkan perbedaan pada perbandingan ini. Di bawah adalah 13 ID berdasarkan cakupan `audits/floor2-mob-timing-hitbox.json`. Level dasar berbeda dari rentang level spawn. Nilai tidak menyatakan berapa XP yang akhirnya dibayarkan.

| Mob ID | Lv | HP | XP | Col | Posture | MobData baris Release |
| --- | --- | --- | --- | --- | --- | --- |
| TremblingOx | 13 | 675 | 120 | 18 | 220 | 3061 |
| RedSpottedBeetle | 11 | 480 | 95 | 14 | 100 | 3149 |
| JaggedWorm | 12 | 465 | 105 | 16 | 180 | 3229 |
| Windwasp | 11 | 285 | 115 | 12 | 90 | 3290 |
| StormHornet | 14 | 420 | 125 | 17 | 140 | 3375 |
| TremblingCow | 15 | 2360 | 520 | 88 | 600 | 3484 |
| BullbousBow | 16 | 2625 | 800 | 128 | 700 | 3600 |
| LesserTaurusStriker | 17 | 715 | 150 | 25 | 260 | 3666 |
| TaurusIronguard | 18 | 825 | 170 | 28 | 320 | 3755 |
| TaurusRinghurler | 18 | 540 | 165 | 27 | 200 | 3842 |
| AsteriusTheTaurusKing | 20 | 13500 | 8000 | 360 | 700 | 4869 |
| BaranTheGeneralTaurus | 19 | 9375 | 1000 | 240 | 600 | 5300 |
| NatoTheColonelTaurus | 18 | 4500 | 700 | 168 | 450 | 5692 |

**Batas bukti:** file lama berisi 103 entri serangan pada cakupan tersebut. Angka ini bukan 103 hasil uji Release. Ekspor baru memakai alias tabel yang digunakan ulang; pada RedSpottedBeetle `MobData:3149–3168` referensi drops dan attacks tampak sama. Pencocokan otomatis berdasarkan nama variabel temporer tidak andal. Status timing, geometri dan hasil sesudah update: **belum terverifikasi**. Jangan memindahkan klaim akurasi Beta ke Release.

## 08 • Status, perjalanan dan fitur yang belum lengkap

### BOSS-01 · Hilangnya target bukan bukti clear — Statis

`06:4437–4480` menaikkan `BR.kills` saat tidak ada target setelah boss pernah terlihat. Bila target muncul lagi, penanda waktu direset sehingga hilang kedua dapat dihitung lagi. `10:1610` menamainya Session Clears. **Tes:** terlihat → hilang satu frame → terlihat → hilang → konfirmasi hasil sekali. Sebelum konfirmasi: 0 clear terverifikasi; sesudahnya maksimal satu untuk percobaan itu.

Menurut changelog, syarat reward termasuk kontribusi minimal 5% HP dan hidup saat boss mati. Pisahkan status `targetMissing`, `clearConfirmed`, `rewardConfirmed` dan `firstKillLife`. Ketiadaan data kontribusi bukan nol dan bukan bukti lolos. Sesi mati lalu bergabung ulang jangan dihitung sebagai klaim reward.

### LIFE-01 · Siklus sesi dan status perjalanan — Statis

- `01:12–43,125–154,253–269`: sesi lama dilepas sebelum keputusan kompatibilitas selesai. Pindahkan keputusan sebelum perubahan state. Batal harus mempertahankan sesi lama. Jangan menaikkan versi terverifikasi hanya berdasarkan nama Release.
- `09_hud_lifecycle:105–112 travelFloor`: hasil pcall tidak dipakai sebelum return true. Pisahkan tidak tersedia, gagal diajukan, menunggu, sampai, kedaluwarsa. Listener kegagalan di `09:125–153` harus berhenti setelah operasi miliknya selesai. Uji dua operasi berurutan dengan error lama tiba terlambat.
- `01:276–328` memuat dependensi dari sumber yang dapat berubah. Dokumentasikan versi yang ditinjau dan hash, jangan menganggap query versi sebagai jaminan isi. `09_logo_asset:14–19` hanya memeriksa panjang dan signature PNG; kegagalan logo seharusnya tidak merusak pengaturan.
- `05:35–91,160` dan `08:855–896,968–1049`: uji pembersihan visual saat kamera, karakter atau profil berubah. Ini kasus uji, bukan klaim kebocoran memori. `07b:30–42,99–109` memakai daftar pilihan statis dengan sebagian lookup dinamis. Cocokkan nama spesies, item makanan, syarat dan status milik setelah pergantian slot.

### GAP-01 · Peta changelog untuk backlog

| Area | Yang sudah terlihat | Yang belum cukup / uji penerimaan |
|---|---|---|
| Wipe dan hadiah | State karakter, inventory dan level | Pisahkan profil akun dari slot. Uji Slot A untuk pembelian lama, cape tester, familiar Nerius dan ras slot. Jangan otomatis menganggap hadiah sudah masuk. |
| Data | Col dan XP dilaporkan | Saldo Data lintas life belum punya model khusus yang terlihat. Uji wipe lalu karakter baru tanpa memindahkan Col. |
| Memories | Proteksi sebagian item dan pembacaan hotbar | Belum tampak UI lengkap untuk strain, duplikat, rank, loadout per senjata dan set. Lihat MEM-01. |
| Combat | Snapshot, kategori aksi dan hasil | Status stat Parry berbeda dari aksi parry. Posture, clash draw, feint, M1 baru dan kontribusi tim perlu pembuktian terpisah. |
| Progression | Target level dibatasi 40; preset stat membaca cap | Periksa bonus life setiap 10 level, kill pertama tiap floor, XP cerita dan validasi reward. |
| Bank | Perlindungan jual lokal | Tidak terlihat pengelola bank bersama. Cek equipped, bound tanpa izin bank, Z dan familiar heart menurut `BankConfig:8–38`. |
| Guild | Belum terlihat halaman weekly contribution khusus | Bedakan peringkat, ownership per floor, bonus perolehan dan waktu reset Senin. Jangan menambah XP lagi bila angka sudah final. |
| Quest / Fishing | Quest generik, memasak empat jenis, Joe, alat bertingkat | Verifikasi sembilan quest, enam rod, dua alat Silver, tiga draught dan sembilan hidangan. |
| Keybind | `10:102,1196–1214` dan keypicker lokal | Pengaturan menu lokal bukan sinkronisasi keybind game. Uji konflik tombol - dan =, input teks, reset dan pergantian layout. |
| Rejoin / menu | Ada siklus rejoin dan HUD | HP dan Toxicity persisten menurut changelog. Jangan reset tampilan ke sehat tanpa snapshot. Bedakan waktu menu dari hitung mundur red time. |

## 09 • Urutan verifikasi sesudah kamu edit

Jalankan dari root `linkstart`. Perintah pertama dan kedua sudah dijalankan pada snapshot audit: **2 kelompok pemeriksaan Release dan 6 kelompok telemetry lulus**. Keduanya tidak membuktikan kesiapan Release. Jangan menggunakan build yang lama pada input yang belum divalidasi karena BLD-01.

```powershell
python tests/release_checks.py
python tests/ap_telemetry.py
git diff --check -- src build.ps1
```

Tambahkan tes untuk kondisi berikut. Stub semua input/output; jangan memakai barang asli atau URL asli. Tandai selesai hanya jika uji negatif dan positif sama-sama sesuai.

| ID | Fixture | Kriteria lulus |
| --- | --- | --- |
| 1. CFG-01 | Quest OFF, 2 quest siap, 1 NPC | Hanya status, 0 interaksi |
| 2. CFG-02 | Preset lama menyebut beli dan webhook | Persetujuan terpisah, tidak lintas profil |
| 3. PRIV-01 | URL dummy dan tujuan kustom invalid | Tidak tersimpan, tidak dikirim ke tujuan lain |
| 4. BLD-01 | Satu modul tidak tertutup | Build gagal dan hash lama bertahan |
| 5. INV-01 | 17 ikan × normal/fallback × count 1/2 | Tidak ada kandidat junk |
| 6. INV-02 | Bahan terreservasi + satu junk yang sengaja diizinkan | Hanya junk muncul |
| 7. INV-03 | UID tetap ada tetapi Col naik karena quest | 0 penjualan terkonfirmasi |
| 8. INV-04 | 118 + 2 mount, lalu tas penuh dan stack tersisa | 118 terpakai lalu hasil bergantung input |
| 9. EQ-01 | Z dari tabel / instance / tier tidak diketahui | Tidak ada pergantian otomatis |
| 10. BZR-01 | Validasi nil, error, ditolak, normal, manual | 0 / 0 / 0 / 1 / 2 stack |
| 11. BZR-02 | UID sama, lock atau count berubah | Batalkan keputusan lama |
| 12. BZR-03 | 150×2, 300×1, 301×3 | Tolak, bersih 275, bersih 875 |
| 13. BZR-04 | Harga baru, slot gagal | Harga tampil, kapasitas unknown |
| 14. FSH-01 | 7 rod tunggal + inventory belum siap | Tidak ada pembelian duplikat |
| 15. FSH-02 | Masak timeout, lalu balasan lambat | Tidak ada percobaan kedua tanpa rekonsiliasi |
| 16. QST-01 | 3 GrottoBlindfish untuk dua kebutuhan | Tidak dihitung dua kali |
| 17. SK-01 | Validator false / nil / error | Locked / unknown / unknown |
| 18. SK-02 | Buka profil Kurenai lama | Jenis baru terbaca, preset lama tidak diasumsikan cocok |
| 19. MEM-01 | Pindah loadout dan karakter | Tidak ada state lama, kapasitas independen |
| 20. XP-01 | 1/0 ke 3/0 serta 1/100 ke 2/20 | 720 dan 64, kedua urutan callback |
| 21. XP-02 | Warrior 80 poin dasar, nol awal | Pratinjau 55 Prowess / 25 Agility |
| 22. TEL-01 | Replay pembacaan lampiran v3 | 32 aksi, 25 hasil, 6 lainnya |
| 23. TEL-03 | SKIP logging mati, buffer penuh, clear | Unknown berbeda dari nol; seq dan pending direset |
| 24. TEL-04 | Persyaratan tim tanpa data rekan | Kontribusi tetap unknown |
| 25. BOSS-01 | Boss hilang sesaat lalu kembali | Tidak menambah clear terverifikasi |
| 26. LIFE-01 | Batal startup atau callback sesi lama | Sesi lama utuh, status baru tidak ditimpa |

### Metode, batas dan jejak sumber

- Baseline: Floor 2 `79696697291467`, ekspor 11 Des 11:51:05. Pembanding: Release Floor 1 `126607615038559`, ekspor 11 Des 21:08:36. Manifes tidak memberi PlaceVersion. Perbedaan lintas floor bukan otomatis perubahan patch. Tidak ada pemeriksaan live baru.
- README menyebut F1 3520, `01:126–129` menyebut F1 3854, F2 2504, F3/F4 belum diverifikasi. Laporan lama menyebut 4221 dari observasi terpisah; dokumen ini tidak mengesahkannya. Label versi dan data eksperimen harus diperlakukan terpisah.
- Literal ItemData 463 → 497 (+34), SkillData 35 → 57 (+22), QuestData 225 → 234 (+9). Tidak ada ID lama yang hilang pada ketiganya. Perbandingan field bukan diff semua ekspresi. Abaikan nilai quest yang hanya muncul sebagai referensi tabel di salah satu sisi. Tabel resep membaca deklarasi input terdekat, bukan eksekusi modul.
- Probe Lua (Lupa) mengekstrak fungsi lokal dari source, menggunakan field katalog dasar dan inventory sintetis. Ekspor game hanya dibaca sebagai teks. Hasil status izin, tier dinamis, eksperimen, gerakan dan hadiah server tidak dapat dipastikan dari file. Sumber log: tiga lampiran JSON pengguna; isi mentah, identitas sesi dan URL tidak disalin.
- `main.lua` cocok setelah normalisasi LF dan penggabungan 12 modul sesuai urutan build. SHA-256 saat audit: `fac44e71b7449e3143706451785a8cb1f58c1e23a858867f7a71bf0e3e989d09`. Lampiran JSON berisi hash per file, daftar ID/field, hasil fixture, agregat dan lima baris HIT v3. Laporan awal tetap utuh.
