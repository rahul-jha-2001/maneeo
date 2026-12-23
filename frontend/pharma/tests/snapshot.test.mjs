import test from 'node:test';
import assert from 'node:assert/strict';
import { canonicalPathForSlug, slugFromPath, viewModel } from '../src/js/snapshot.js';

// Fixture matching GET /api/public/p/{slug} (pharma/backend/src/publishing/public_router.py
// and snapshot.py build() output for in-up-retail-v1 and in-up-hospital-v1).
const RETAIL_RESPONSE = {
  slug: 'sharma-medical',
  published_at: '2026-12-18T08:00:00Z',
  stock_verified_at: '2026-12-09T08:00:00Z',
  is_stale: true,
  snapshot: {
    schema: 1,
    rule_id: 'in-up-retail-v1',
    stock_display: 'quantity',
    premises: {
      name: 'Sharma Medical Store',
      address: '12 Hazratganj, Lucknow, 226001',
      district: 'Lucknow',
      contact_phone: '+919999900001',
    },
    licences: [
      {
        licence_type: 'form_20',
        number: 'UP-LKO-20-1001',
        holder_name: 'Rajesh Sharma',
        valid_until: '2029-03-31',
      },
    ],
    pharmacists: [
      {
        name: 'Rakesh Kumar Verma',
        registration_number: 'UPPC-54821',
        council: 'Uttar Pradesh Pharmacy Council',
        photo: '/api/public/files/11111111-1111-1111-1111-111111111111',
      },
    ],
    stock: [
      {
        brand_name: 'Paracetamol',
        generic_name: 'Acetaminophen',
        strength: '500mg',
        dosage_form: 'Tablet',
        manufacturer: 'Cipla',
        pack_size: '10 tabs',
        unit: 'strip',
        quantity: 140,
      },
      {
        brand_name: 'Unknown Med',
        generic_name: null,
        strength: null,
        dosage_form: 'Syrup',
        manufacturer: 'Alkem',
        pack_size: '100ml',
        unit: 'bottle',
        quantity: null,
      },
    ],
    price_lists: [
      {
        manufacturer: 'Cipla',
        title: 'Price List 2026',
        version_label: 'v1',
        effective_from: '2026-04-01',
        file: '/api/public/files/22222222-2222-2222-2222-222222222222',
      },
    ],
  },
};

const HOSPITAL_RESPONSE = {
  slug: 'city-hospital-pharma',
  published_at: '2026-12-18T08:00:00Z',
  stock_verified_at: '2026-12-17T08:00:00Z',
  is_stale: false,
  snapshot: {
    schema: 1,
    rule_id: 'in-up-hospital-v1',
    stock_display: 'quantity',
    premises: {
      name: 'City Hospital Pharmacy',
      address: 'Civil Lines, Prayagraj',
      district: 'Prayagraj',
      contact_phone: '+919999900002',
    },
    licences: [],
    pharmacists: [],
    stock: [
      {
        brand_name: 'Ceftriaxone',
        generic_name: 'Ceftriaxone',
        strength: '1g',
        dosage_form: 'Injection',
        manufacturer: 'Aristo',
        pack_size: '1 vial',
        unit: 'vial',
        quantity: 25,
        ptr: 4250,
        ptc: 5800,
      },
    ],
    price_lists: [],
  },
};

test('slugFromPath extracts single slug segment and rejects empty or nested paths', () => {
  assert.equal(slugFromPath('/p/sharma-medical'), 'sharma-medical');
  assert.equal(slugFromPath('/p/'), null);
  assert.equal(slugFromPath('/p/a/b'), null);
  assert.equal(slugFromPath('/other/sharma'), null);
});

test('viewModel computes stale 9 days and preserves integer and null quantities', () => {
  const vm = viewModel(RETAIL_RESPONSE, new Date('2026-12-18T09:00:00Z'));
  assert.equal(vm.header.name, 'Sharma Medical Store');
  assert.equal(vm.header.district, 'Lucknow');
  assert.equal(vm.header.contactPhone, '+919999900001');
  assert.equal(vm.isHospital, false);
  assert.deepEqual(vm.stale, { is: true, days: 9 });
  assert.equal(vm.publishedAt, '2026-12-18T08:00:00Z');
  assert.equal(vm.licences.length, 1);
  assert.equal(vm.pharmacists.length, 1);
  assert.equal(vm.medicines.length, 2);
  assert.equal(vm.medicines[0].quantity, 140);
  assert.equal(vm.medicines[1].quantity, null);
  assert.equal(vm.priceLists.length, 1);
});

test('viewModel detects hospital pharmacy and includes PTR and PTC', () => {
  const vm = viewModel(HOSPITAL_RESPONSE, new Date('2026-12-18T09:00:00Z'));
  assert.equal(vm.isHospital, true);
  assert.deepEqual(vm.stale, { is: false, days: 1 });
  assert.equal(vm.medicines[0].ptr, 4250);
  assert.equal(vm.medicines[0].ptc, 5800);
});

test('canonicalPathForSlug builds replacement path keeping query and hash', () => {
  assert.equal(canonicalPathForSlug('old-slug', 'old-slug', '?a=1', '#stock'), null);
  assert.equal(canonicalPathForSlug('old-slug', '', '?a=1', '#stock'), null);
  assert.equal(canonicalPathForSlug('old-slug', null, '?a=1', '#stock'), null);
  assert.equal(
    canonicalPathForSlug('old-slug', 'new-slug', '?lang=en', '#pub-stock-h'),
    '/p/new-slug?lang=en#pub-stock-h'
  );
  assert.equal(canonicalPathForSlug('old-slug', 'new-slug'), '/p/new-slug');
});
