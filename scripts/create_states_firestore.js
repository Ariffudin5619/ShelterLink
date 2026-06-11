/**
 * Script to populate Firestore with Malaysian states and their districts.
 *
 * Usage:
 * 1. Create a Firebase service account JSON and save as `scripts/serviceAccountKey.json`.
 * 2. Run:
 *    npm init -y
 *    npm install firebase-admin
 *    node scripts/create_states_firestore.js
 */

const admin = require('firebase-admin');
const fs = require('fs');
const path = require('path');

const keyPath = path.join(__dirname, 'serviceAccountKey.json');
if (!fs.existsSync(keyPath)) {
  console.error('serviceAccountKey.json not found in scripts/. Place your Firebase service account key there.');
  process.exit(1);
}

const serviceAccount = require(keyPath);
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();

const states = [
  {
    stateName: 'Johor',
    districts: [
      { districtName: 'Batu Pahat' },
      { districtName: 'Johor Bahru' },
      { districtName: 'Kluang' },
      { districtName: 'Kota Tinggi' },
      { districtName: 'Mersing' },
      { districtName: 'Muar' },
      { districtName: 'Pontian' },
      { districtName: 'Segamat' },
      { districtName: 'Kulai' },
      { districtName: 'Ledang' }
    ]
  },
  {
    stateName: 'Kedah',
    districts: [
      { districtName: 'Baling' },
      { districtName: 'Bandar Baharu' },
      { districtName: 'Kota Setar' },
      { districtName: 'Kuala Muda' },
      { districtName: 'Kubang Pasu' },
      { districtName: 'Kulim' },
      { districtName: 'Langkawi' },
      { districtName: 'Padang Terap' },
      { districtName: 'Pendang' },
      { districtName: 'Pokok Sena' },
      { districtName: 'Sik' },
      { districtName: 'Yan' }
    ]
  },
  {
    stateName: 'Kelantan',
    districts: [
      { districtName: 'Bachok' },
      { districtName: 'Gua Musang' },
      { districtName: 'Jeli' },
      { districtName: 'Kota Bharu' },
      { districtName: 'Kuala Krai' },
      { districtName: 'Machang' },
      { districtName: 'Pasir Mas' },
      { districtName: 'Pasir Puteh' },
      { districtName: 'Tanah Merah' },
      { districtName: 'Tumpat' }
    ]
  },
  {
    stateName: 'Malacca',
    districts: [
      { districtName: 'Alor Gajah' },
      { districtName: 'Central Melaka' },
      { districtName: 'Jasin' }
    ]
  },
  {
    stateName: 'Negeri Sembilan',
    districts: [
      { districtName: 'Jelebu' },
      { districtName: 'Jempol' },
      { districtName: 'Kuala Pilah' },
      { districtName: 'Port Dickson' },
      { districtName: 'Rembau' },
      { districtName: 'Seremban' },
      { districtName: 'Tampin' }
    ]
  },
  {
    stateName: 'Pahang',
    districts: [
      { districtName: 'Bentong' },
      { districtName: 'Bera' },
      { districtName: 'Cameron Highlands' },
      { districtName: 'Jerantut' },
      { districtName: 'Kuantan' },
      { districtName: 'Lipis' },
      { districtName: 'Maran' },
      { districtName: 'Pekan' },
      { districtName: 'Raub' },
      { districtName: 'Rompin' },
      { districtName: 'Temerloh' }
    ]
  },
  {
    stateName: 'Perak',
    districts: [
      { districtName: 'Batang Padang' },
      { districtName: 'Hulu Perak' },
      { districtName: 'Kinta' },
      { districtName: 'Kerian' },
      { districtName: 'Kuala Kangsar' },
      { districtName: 'Larut, Matang dan Selama' },
      { districtName: 'Manjung' },
      { districtName: 'Muallim' },
      { districtName: 'Kampar' },
      { districtName: 'Bagan Datuk' },
      { districtName: 'Hilir Perak' }
    ]
  },
  {
    stateName: 'Perlis',
    districts: [
      { districtName: 'Perlis' }
    ]
  },
  {
    stateName: 'Pulau Pinang',
    districts: [
      { districtName: 'Central Seberang Perai' },
      { districtName: 'North Seberang Perai' },
      { districtName: 'Northeast Penang Island' },
      { districtName: 'South Seberang Perai' },
      { districtName: 'Southwest Penang Island' }
    ]
  },
  {
    stateName: 'Sabah',
    districts: [
      { districtName: 'Beluran' },
      { districtName: 'Kinabatangan' },
      { districtName: 'Kota Belud' },
      { districtName: 'Kota Kinabalu' },
      { districtName: 'Kota Marudu' },
      { districtName: 'Kuala Penyu' },
      { districtName: 'Kudat' },
      { districtName: 'Kunak' },
      { districtName: 'Lahad Datu' },
      { districtName: 'Papar' },
      { districtName: 'Penampang' },
      { districtName: 'Pitas' },
      { districtName: 'Ranau' },
      { districtName: 'Sandakan' },
      { districtName: 'Semporna' },
      { districtName: 'Sipitang' },
      { districtName: 'Tambunan' },
      { districtName: 'Tawau' },
      { districtName: 'Tenom' },
      { districtName: 'Tongod' },
      { districtName: 'Tuaran' }
    ]
  },
  {
    stateName: 'Sarawak',
    districts: [
      { districtName: 'Bau' },
      { districtName: 'Belaga' },
      { districtName: 'Betong' },
      { districtName: 'Bintulu' },
      { districtName: 'Daro' },
      { districtName: 'Dalat' },
      { districtName: 'Kapit' },
      { districtName: 'Kuching' },
      { districtName: 'Lawas' },
      { districtName: 'Limbang' },
      { districtName: 'Lubok Antu' },
      { districtName: 'Marudi' },
      { districtName: 'Miri' },
      { districtName: 'Mukah' },
      { districtName: 'Samarahan' },
      { districtName: 'Saratok' },
      { districtName: 'Sarikei' },
      { districtName: 'Sibu' },
      { districtName: 'Simunjan' },
      { districtName: 'Sri Aman' },
      { districtName: 'Subis' },
      { districtName: 'Tatau' }
    ]
  },
  {
    stateName: 'Selangor',
    districts: [
      { districtName: 'Gombak' },
      { districtName: 'Hulu Langat' },
      { districtName: 'Hulu Selangor' },
      { districtName: 'Klang' },
      { districtName: 'Kuala Langat' },
      { districtName: 'Kuala Selangor' },
      { districtName: 'Petaling' },
      { districtName: 'Sepang' },
      { districtName: 'Sabak Bernam' }
    ]
  },
  {
    stateName: 'Terengganu',
    districts: [
      { districtName: 'Besut' },
      { districtName: 'Dungun' },
      { districtName: 'Hulu Terengganu' },
      { districtName: 'Kemaman' },
      { districtName: 'Kuala Nerus' },
      { districtName: 'Kuala Terengganu' },
      { districtName: 'Marang' },
      { districtName: 'Setiu' }
    ]
  },
  {
    stateName: 'Kuala Lumpur',
    districts: [ { districtName: 'Kuala Lumpur' } ]
  },
  {
    stateName: 'Labuan',
    districts: [ { districtName: 'Labuan' } ]
  },
  {
    stateName: 'Putrajaya',
    districts: [ { districtName: 'Putrajaya' } ]
  }
];

function slugify(text) {
  return text
    .toString()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}

async function run() {
  for (const s of states) {
    const id = slugify(s.stateName);
    const stateRef = db.collection('states').doc(id);
    console.log('Writing state', s.stateName, '->', id);
    await stateRef.set({ stateName: s.stateName });

    const batch = db.batch();
    for (const d of s.districts) {
      const dRef = stateRef.collection('districts').doc();
      batch.set(dRef, { districtName: d.districtName });
    }
    await batch.commit();
  }
  console.log('Done.');
  process.exit(0);
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
