<?php

namespace App\Http\Controllers;

use App\Models\MataKuliah;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class MataKuliahController extends Controller
{
    // 1. GET: Ambil semua data matkul milik user yang login
    public function index()
    {
        $matkul = MataKuliah::where('user_id', Auth::id())
                            ->orderBy('created_at', 'desc')
                            ->get();

        return response()->json([
            'status' => 'success',
            'data' => $matkul
        ], 200);
    }

    // 2. POST: Simpan data matkul baru
    public function store(Request $request)
    {
        $request->validate([
            'nama_matkul' => 'required|string',
        ]);

        $matkul = MataKuliah::create([
            'user_id' => Auth::id(), // Ambil ID user dari token otomatis
            'nama_matkul' => $request->nama_matkul,
        ]);

        return response()->json([
            'status' => 'success',
            'message' => 'Mata kuliah berhasil ditambahkan',
            'data' => $matkul
        ], 201);
    }

    // 3. PUT: Edit data matkul
    public function update(Request $request, $id)
    {
        $request->validate([
            'nama_matkul' => 'required|string',
        ]);

        $matkul = MataKuliah::find($id);

        if (!$matkul) {
            return response()->json(['message' => 'Mata kuliah tidak ditemukan'], 404);
        }

        // Keamanan: Pastikan hanya pemilik yang bisa edit
        if ($matkul->user_id != Auth::id()) {
            return response()->json(['message' => 'Tidak diizinkan!'], 403);
        }

        $matkul->update([
            'nama_matkul' => $request->nama_matkul
        ]);

        return response()->json([
            'status' => 'success',
            'message' => 'Mata kuliah berhasil diperbarui',
            'data' => $matkul
        ], 200);
    }

    // 4. DELETE: Hapus data matkul
    public function destroy($id)
    {
        $matkul = MataKuliah::find($id);

        if (!$matkul) {
            return response()->json(['message' => 'Mata kuliah tidak ditemukan'], 404);
        }

        // Keamanan: Pastikan hanya pemilik yang bisa hapus
        if ($matkul->user_id != Auth::id()) {
            return response()->json(['message' => 'Tidak diizinkan!'], 403);
        }

        $matkul->delete();

        return response()->json([
            'status' => 'success',
            'message' => 'Mata kuliah berhasil dihapus'
        ], 200);
    }
}