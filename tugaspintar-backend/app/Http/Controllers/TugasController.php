<?php

namespace App\Http\Controllers;

use App\Models\Tugas;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage; // <--- Wajib ditambahkan
use Illuminate\Support\Facades\Auth;    // <--- Wajib ditambahkan

class TugasController extends Controller
{
    // 1. TAMPILKAN SEMUA TUGAS (GET)
    public function index(Request $request)
    {
        $semua_tugas = Tugas::where('user_id', $request->user()->id)
            ->orderBy('tanggal_deadline', 'asc')
            ->get();
        return response()->json([
            'pesan' => 'Data tugas berhasil diambil', 
            'data' => $semua_tugas
        ]);
    }

    // 1B. TAMPILKAN DETAIL TUGAS BERDASARKAN ID (GET by ID)
    public function show(Request $request, $id)
    {
        $tugas = Tugas::where('id', $id)
            ->where('user_id', $request->user()->id)
            ->first();

        if (!$tugas) {
            return response()->json(['pesan' => 'Tugas tidak ditemukan'], 404);
        }

        return response()->json([
            'pesan' => 'Detail tugas berhasil diambil',
            'data' => $tugas
        ], 200);
    }

    // 2. SIMPAN TUGAS BARU
    public function store(Request $request)
    {
        $request->validate([
            'judul' => 'required|string|max:255',
        ]);

        // Kiri: Kolom Database | Kanan: Input Postman/Flutter
        $tugas_baru = Tugas::create([ 
            'user_id' => $request->user()->id,
            'mata_kuliah_id' => $request->mata_kuliah_id, 
            'judul' => $request->judul,
            'deskripsi' => $request->deskripsi,
            'tanggal_deadline' => $request->tanggal_deadline,
            'waktu_deadline' => $request->waktu_deadline,
            'pengingat' => $request->pengingat,
            'prioritas' => $request->prioritas ?? 'Sedang',
            'status' => $request->status ?? 'Belum Selesai',
            'sumber' => $request->sumber ?? 'Manual',
        ]);

        return response()->json([
            'pesan' => 'Tugas berhasil ditambahkan', 
            'data' => $tugas_baru
        ], 201);
    }

    // 3. UBAH DATA TUGAS & UPLOAD BUKTI
    public function update(Request $request, $id)
    {
        // Mencari data menggunakan model Tugas
        $tugas = Tugas::where('user_id', Auth::id())->findOrFail($id);

        if ($request->has('status')) {
            $tugas->status = $request->status;
        }
        if ($request->has('bukti_laporan')) {
            $tugas->bukti_laporan = $request->bukti_laporan;
        }

        // Logika penerimaan dan penyimpanan file gambar fisik
        if ($request->hasFile('bukti_foto')) {
            // Hapus foto lama jika sebelumnya sudah ada
            if ($tugas->bukti_foto) {
                Storage::delete('public/' . $tugas->bukti_foto);
            }
            // Simpan foto baru ke folder storage/app/public/bukti_tugas
            $path = $request->file('bukti_foto')->store('bukti_tugas', 'public');
            $tugas->bukti_foto = $path;
        }

        $tugas->save();

        return response()->json([
            'message' => 'Tugas berhasil diupdate',
            'data' => $tugas
        ], 200);
    }

    // 4. HAPUS TUGAS
    public function destroy(Request $request, $id)
    {
        $tugas = Tugas::where('id', $id)->where('user_id', $request->user()->id)->first();

        if (!$tugas) {
            return response()->json(['pesan' => 'Tugas tidak ditemukan'], 404);
        }

        $tugas->delete();

        return response()->json(['pesan' => 'Tugas berhasil dihapus']);
    }
}