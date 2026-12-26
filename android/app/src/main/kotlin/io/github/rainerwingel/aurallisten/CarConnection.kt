package io.github.rainerwingel.aurallisten

import android.content.Context
import android.net.Uri

// The provider androidx.car.app's CarConnection reads (Android Auto app
// and Android Automotive publish it): 0 = not connected, 1 = built-in
// car system, 2 = phone projected to the car. No provider = no car.
object CarConnection {
    fun isConnected(context: Context): Boolean =
        try {
            context.contentResolver.query(
                Uri.parse("content://androidx.car.app.connection"),
                arrayOf("CarConnectionState"),
                null,
                null,
                null,
            )?.use { cursor ->
                val column = cursor.getColumnIndex("CarConnectionState")
                column >= 0 && cursor.moveToNext() && cursor.getInt(column) != 0
            } ?: false
        } catch (e: Exception) {
            false
        }
}
