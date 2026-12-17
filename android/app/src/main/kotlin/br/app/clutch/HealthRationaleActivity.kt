package br.app.clutch

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * Health Connect pede uma tela que explique o uso dos dados de saúde: abre a política de
 * privacidade (a mesma da loja e do site) e fecha.
 */
class HealthRationaleActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://clutch.app.br/privacidade")))
        finish()
    }
}
