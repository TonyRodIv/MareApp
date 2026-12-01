package com.mare.mare

import java.text.Normalizer
import java.util.Locale
import kotlin.math.max
import kotlin.math.roundToInt

data class ParsedBankExpense(
    val name: String,
    val nameDetected: Boolean,
    val cents: Int,
    val installments: Int,
    val cardLast4: String,
    val paymentMethod: String,
    val bankName: String,
    val packageName: String,
    val rawText: String,
)

object BankNotificationParser {
    const val WALLET_GOOGLE = "com.google.android.apps.walletnfcrel"
    const val WALLET_GMS = "com.google.android.gms"
    const val WALLET_SAMSUNG = "com.samsung.android.spay"
    const val WALLET_SAMSUNG_GEAR = "com.samsung.android.samsungpay.gear"

    private val walletPackages = setOf(
        WALLET_GOOGLE,
        WALLET_SAMSUNG,
        WALLET_SAMSUNG_GEAR,
    )

    private val bankPackages = mapOf(
        // Nubank
        "com.nu.production" to "Nubank",
        // Itaú + Itaú Cartões + Personnalité + Uniclass + iti
        "com.itau" to "Itaú",
        "br.com.itau.cartoes" to "Itaú",
        "com.itau.pers" to "Itaú",
        "com.itau.emp" to "Itaú",
        "br.com.itau.uniclass" to "Itaú",
        "com.itau.personnalite" to "Itaú",
        "com.itau.iti" to "iti",
        // Inter
        "br.com.intermedium" to "Inter",
        // Bradesco + Bradesco Cartões + Next
        "com.bradesco" to "Bradesco",
        "com.bradesco.prime" to "Bradesco",
        "com.bradesco.exclusive" to "Bradesco",
        "br.com.bradesco.cartoes" to "Bradesco",
        "br.com.bradesco.next" to "Next",
        // Santander + Way
        "com.santander.app" to "Santander",
        "com.santander.way" to "Santander",
        // Banco do Brasil + Ourocard
        "br.com.bb.android" to "Banco do Brasil",
        "br.com.bb.ourocard" to "Banco do Brasil",
        // Caixa + Caixa Tem + Cartões Caixa
        "br.com.gabba.Caixa" to "Caixa",
        "br.gov.caixa.tem" to "Caixa",
        "br.gov.caixa.cartoes" to "Caixa",
        // C6 Bank
        "com.c6bank.app" to "C6 Bank",
        // Carteiras digitais & contas de pagamento
        "com.picpay" to "PicPay",
        "com.mercadopago.wallet" to "Mercado Pago",
        "br.com.uol.ps.myaccount" to "PagBank",
        "com.btg.pactual.digital" to "BTG",
        "com.btgpactual.banking" to "BTG",
        "br.com.xp.carteira" to "XP",
        "br.com.rico.mobile" to "Rico",
        "br.com.neon" to "Neon",
        "br.com.willbank" to "Will Bank",
        "br.com.sicredi.app" to "Sicredi",
        "br.com.sicoob.sisbr" to "Sicoob",
        "com.recargapay" to "RecargaPay",
        "com.nomadglobal.app" to "Nomad",
        "com.transferwise.android" to "Wise",
        // Carteiras NFC (Google Wallet / Samsung Wallet)
        WALLET_GOOGLE to "Carteira",
        WALLET_SAMSUNG to "Carteira",
        WALLET_SAMSUNG_GEAR to "Carteira",
    )

    private val blockedKeywords = listOf(
        "pix recebido",
        "voce recebeu",
        "recebeu um pix",
        "recebeu uma transferencia",
        "transferencia recebida",
        "deposito recebido",
        "compra negada",
        "compra recusada",
        "transacao negada",
        "transacao recusada",
        "nao aprovada",
        "nao foi aprovada",
        "compra cancelada",
        "voce reconhece",
        "reconhece essa compra",
        "reconhece a compra",
        "fatura fechada",
        "fatura disponivel",
        "pagamento da fatura",
        "fatura paga",
        "estorno",
        "reembolso",
        "cashback",
        "rendeu",
        "codigo de verificacao",
        "token",
        "limite disponivel",
        "aumento de limite",
        "saldo disponivel",
    )

    private val allowedKeywords = listOf(
        "compra aprovada",
        "compra no credito",
        "compra no debito",
        "compra realizada",
        "compra parcelada",
        "compra de r$",
        "compra em ",
        "aprovada em ",
        "aprovado em ",
        "foi aprovada",
        "foi aprovado",
        "voce gastou",
        "voce realizou uma compra",
        "pix enviado",
        "pix para ",
        "enviou um pix",
        "transferencia enviada",
        "transferencia realizada",
        "enviou uma transferencia",
        "voce transferiu",
        "pagamento efetuado",
        "pagamento aprovado",
        "pagamento realizado",
        "pagamento confirmado",
        "pagamento com nupay",
        "pagamento de r$",
        "voce pagou",
        "pagou r$",
        "debito automatico",
        "cobrado",
        "assinatura",
    )

    private val allowedRegex = Regex(
        """\b(?:compra|pagamento|transacao|pix|ourocard)\b[\s\S]{0,60}\b(?:aprovad[oa]|realizad[oa]|efetuad[oa]|enviad[oa]|confirmad[oa])\b"""
    )

    private val amountRegex = Regex("""R\$\s*([\d.]+,\d{2}|\d+(?:[.,]\d{2})?)""")
    private val installmentWithAmountRegex = Regex(
        """(?i)\b(\d{1,2})\s*x\s*(?:de\s*)?R\$\s*([\d.]+,\d{2}|\d+(?:[.,]\d{2})?)"""
    )
    private val installmentCountRegex = Regex(
        """(?i)(?:\bem\s+|\bparcelad[oa]\s+em\s+)(\d{1,2})\s*x\b"""
    )
    private val cardLast4Regex = Regex(
        """(?i)(?:final|ourocard\s+final|terminado\s+em|\*{2,4}|•{2,4})\s*(\d{4})\b"""
    )
    private val walletBankRegex = Regex(
        """(?i)(?:\bcom\s+|\()(Nubank|Ita[uú]|Inter|Bradesco|Santander|Banco do Brasil|Ourocard|Caixa|C6(?:\s*Bank)?|PicPay|Mercado\s*Pago|PagBank|BTG|XP|Neon|Next|Will(?:\s*Bank)?|Sicredi|Sicoob|Nomad|Wise)\b"""
    )

    // Padrões ordenados para extrair o estabelecimento a partir do corpo (text) sem confundir com o título.
    private val bodyMerchantPatterns = listOf(
        // Nubank / NuPay / Inter: "Compra de R$ 24,90 APROVADA em CASA VIEIRA PATIO para o cartão..."
        // NuPay: "R$ 13,60 no débito com NuPay APROVADO em 99."
        Regex("""(?i)\baprovad[oa]\s+(?:em\s+\d{1,2}\s*x\s+)?(?:em|no|na)\s+([^\n]+)"""),
        // Bradesco: "...realizada no estabelecimento CAFE DO PONTO com cartão..."
        Regex("""(?i)\bestabelecimento\s*[:\-]?\s+([^\n]+)"""),
        // Ourocard / Itaú / Santander / C6 / BB: "R$ 95,40 em ASSAI ATACADISTA em 01/12..." ou "R$ 240,00 em 2x em FARMACIA X foi aprovada"
        Regex("""(?i)R\$\s*(?:[\d.]+,\d{2}|\d+(?:[.,]\d{2})?)\)?(?:\s+em\s+\d{1,2}\s*x(?:\s+de\s+R\$\s*[\d.,]+)?)?\s+(?:no\s+cr[eé]dito\s+|no\s+d[eé]bito\s+)?(?:aprovad[oa]\s+)?(?:em|no|na)\s+(?!(?:cr[eé]dito|d[eé]bito|cart[aã]o|seu\s+cart[aã]o|ourocard|conta|nupay|pix|aproxima[cç][aã]o|vista|\d{1,2}\s*x|\d{2}/\d{2})\b)([^\n]+)"""),
        // Samsung Wallet: "CASA VIEIRA PATIO - R$ 24,90"
        Regex("""^([A-Za-z0-9À-ÿ][A-Za-z0-9À-ÿ\s&*._'-]{1,36}?)\s+-\s+R\$\s*[\d.,]+"""),
        // Genérico seguro no corpo: "compra ... em PADARIA CENTRAL"
        Regex("""(?i)\b(?:compra|pagamento|gasto|transa[cç][aã]o)\b[^\n]*?\b(?:em|no|na)\s+(?!(?:cr[eé]dito|d[eé]bito|cart[aã]o|seu\s+cart[aã]o|ourocard|conta|nupay|pix|aproxima[cç][aã]o|vista|\d{1,2}\s*x|\d{2}/\d{2})\b)([^\n]+)"""),
        // Pix / Transferência / Pagamento para destinatário: "Pix enviado de R$ 35,00 para JOAO SILVA"
        Regex("""(?i)\b(?:pix|transfer[eê]ncia|pagamento|boleto|pagou|transferiu)\b[^\n]*?\bpara\s+(?!(?:o\s+cart[aã]o|sua\s+conta)\b)([^\n]+)"""),
    )

    private val trailingNoiseRegex = Regex(
        """(?i)(?:\s+(?:para\s+o\s+cart[aã]o|no\s+cart[aã]o|com\s+o\s+cart[aã]o|com\s+seu\s+cart[aã]o|com\s+cart[aã]o|com\s+final|cart[aã]o\s+(?:com\s+)?final|final\s+\d{4}|terminado\s+em\s+\d{4}|em\s+\d{1,2}\s*x\b|parcelad[oa]\b|foi\s+aprovad[oa]\b|foi\s+efetuad[oa]\b|às\s+\d{1,2}[h:]|as\s+\d{1,2}[h:]|em\s+\d{2}/\d{2}|no\s+valor\s+de\b|valor\s+de\s+R\$|via\s+pix\b)|\s*\([^)]*(?:final|\d{4}|mastercard|visa|elo|nubank|itau|itaú|inter|bradesco|santander)[^)]*\)).*$"""
    )

    private val acquirerPrefixRegex = Regex(
        """^(?i)(?:DL|DLOCAL|MP|MERCPAGO|MERCADOPAGO|PAG|PAGSEGURO|PG|PGTO|EBN|EBANX|EC|STONE|TON|SUMUP|CIELO|REDE|GETNET|PAYPAL|STRIPE|ASAAS|VINDI|HOTMART|KIWIFY|EDUZZ|APPMAX|PAGARME|PAGAR\.ME|PICPAY|AME|DM|HTML|SQ)\s*\*\s*"""
    )

    private val corporateSuffixRegex = Regex(
        """(?i)\s+\b(?:LTDA|ME|EPP|EIRELI|S/?A|PAGAMENTOS|INSTITUICAO\s+DE\s+PAGAMENTO|DO\s+BRASIL)\b\.?$"""
    )

    private val rejectedMerchantFolded = setOf(
        "compra",
        "compra aprovada",
        "compra realizada",
        "credito",
        "debito",
        "credito aprovada",
        "credito aprovado",
        "debito aprovada",
        "debito aprovado",
        "no credito",
        "no debito",
        "pagamento",
        "pagamento aprovado",
        "pagamento efetuado",
        "nupay",
        "pix",
        "pix enviado",
        "transferencia",
        "cartao",
        "o cartao",
        "seu cartao",
        "sua conta",
        "ourocard",
        "aproximacao",
        "a vista",
        "avista",
        "estabelecimento",
        "o estabelecimento",
        "loja",
        "notificacao",
        "samsung wallet",
        "samsung pay",
        "carteira do google",
        "google wallet",
    )

    private val genericTitleKeywords = listOf(
        "compra",
        "aprovad",
        "pagamento",
        "pix",
        "transferencia",
        "debito",
        "credito",
        "notificacao",
        "alerta",
        "aviso",
        "transacao",
        "voce ",
        "fatura",
        "cartao",
        "ourocard",
        "nupay",
        "samsung wallet",
        "samsung pay",
        "google wallet",
        "carteira",
    )

    private val lowercaseParticles = setOf("de", "da", "do", "das", "dos", "e", "em", "na", "no")

    fun isWalletPackage(packageName: String): Boolean = packageName in walletPackages

    fun isSupportedBank(packageName: String): Boolean = bankPackages.containsKey(packageName)

    fun bankNameFor(packageName: String): String? = bankPackages[packageName]

    fun parse(packageName: String, title: String, text: String): ParsedBankExpense? {
        val defaultBank = bankPackages[packageName] ?: return null
        val cleanTitle = title.trim()
        val cleanText = text.trim()
        val fullRaw = "$cleanTitle\n$cleanText".trim()
        if (fullRaw.isEmpty()) return null
        val folded = fold(fullRaw)

        if (blockedKeywords.any { folded.contains(it) }) return null

        val isWallet = isWalletPackage(packageName)
        if (!isWallet) {
            val allowed = allowedKeywords.any { folded.contains(it) } ||
                allowedRegex.containsMatchIn(folded)
            if (!allowed) return null
        }

        val (cents, installments) = extractAmountAndInstallments(fullRaw) ?: return null
        if (cents <= 0 || cents > 100_000_000) return null

        val bankName = if (isWallet) {
            val extracted = walletBankRegex.find(fullRaw)?.groupValues?.getOrNull(1)?.trim().orEmpty()
            when {
                extracted.equals("Ourocard", ignoreCase = true) -> "Banco do Brasil"
                extracted.isNotEmpty() -> extracted
                else -> defaultBank
            }
        } else {
            defaultBank
        }

        val cardLast4 = cardLast4Regex.find(fullRaw)?.groupValues?.getOrNull(1).orEmpty()
        val paymentMethod = detectPaymentMethod(folded, installments, isWallet)
        val (merchantName, detected) = extractMerchant(cleanTitle, cleanText, bankName)

        return ParsedBankExpense(
            name = merchantName,
            nameDetected = detected,
            cents = cents,
            installments = installments,
            cardLast4 = cardLast4,
            paymentMethod = paymentMethod,
            bankName = bankName,
            packageName = packageName,
            rawText = cleanText.ifEmpty { cleanTitle },
        )
    }

    private fun extractAmountAndInstallments(raw: String): Pair<Int, Int>? {
        val allAmounts = amountRegex.findAll(raw).mapNotNull { parseMoneyToCents(it.groupValues[1]) }.toList()
        if (allAmounts.isEmpty()) return null

        val instWithVal = installmentWithAmountRegex.find(raw)
        if (instWithVal != null) {
            val count = (instWithVal.groupValues[1].toIntOrNull() ?: 1).coerceIn(1, 48)
            val perCents = parseMoneyToCents(instWithVal.groupValues[2])
            if (count > 1 && perCents != null && perCents > 0) {
                // Cobre tanto "Compra de R$ 200,00 em 4x de R$ 50,00" quanto
                // "4x de R$ 50,00 (total R$ 200,00)" e "Compra em 4x de R$ 50,00".
                val maxAmount = allAmounts.maxOrNull() ?: perCents
                val total = if (allAmounts.size >= 2 && maxAmount > perCents) {
                    maxAmount
                } else {
                    perCents * count
                }
                return max(total, perCents) to count
            }
        }

        val countMatch = installmentCountRegex.find(raw)
        val installments = (countMatch?.groupValues?.getOrNull(1)?.toIntOrNull() ?: 1).coerceIn(1, 48)
        return allAmounts.first() to installments
    }

    private fun parseMoneyToCents(rawNum: String): Int? {
        val trimmed = rawNum.trim()
        val normalized = if (trimmed.contains(',') && trimmed.contains('.')) {
            trimmed.replace(".", "").replace(',', '.')
        } else if (trimmed.contains(',')) {
            trimmed.replace(',', '.')
        } else {
            trimmed
        }
        val d = normalized.toDoubleOrNull() ?: return null
        return (d * 100.0).roundToInt()
    }

    private fun detectPaymentMethod(folded: String, installments: Int, isWallet: Boolean): String {
        return when {
            folded.contains("pix") -> "Pix"
            folded.contains("nupay") && folded.contains("debito") -> "NuPay · Débito"
            folded.contains("nupay") -> "NuPay"
            folded.contains("debito") -> "Débito"
            folded.contains("credito") || installments > 1 -> "Crédito"
            isWallet -> "Aproximação"
            else -> ""
        }
    }

    fun extractMerchant(title: String, text: String, bankName: String): Pair<String, Boolean> {
        // 1. Tenta extrair primeiro do corpo da notificação (onde os bancos colocam o estabelecimento real)
        for (pattern in bodyMerchantPatterns) {
            val m = pattern.find(text) ?: continue
            val rawCandidate = m.groupValues.getOrNull(1).orEmpty()
            val cleaned = cleanAndResolveMerchant(rawCandidate, bankName)
            if (cleaned != null) return cleaned to true
        }

        // 2. Nas carteiras digitais (Google Wallet / Samsung Wallet), o título geralmente é o próprio nome da loja
        if (title.isNotBlank() && !isGenericTitle(title, bankName)) {
            val cleanedTitle = cleanAndResolveMerchant(title, bankName)
            if (cleanedTitle != null) return cleanedTitle to true
        }

        // 3. Não veio estabelecimento identificável -> mantém como "Compra" e pede nome ao usuário
        return "Compra" to false
    }

    private fun isGenericTitle(title: String, bankName: String): Boolean {
        val f = fold(title).trim()
        if (f.isEmpty()) return true
        val fBank = fold(bankName).trim()
        if (f == fBank) return true
        return genericTitleKeywords.any { f.contains(it) }
    }

    private fun cleanAndResolveMerchant(rawCandidate: String, bankName: String): String? {
        var s = rawCandidate
            .replace(trailingNoiseRegex, "")
            .replace(Regex("""^(?i)(?:o\s+)?estabelecimento\s+"""), "")
            .trim()
            .trimEnd('.', ',', ';', '!', '?', '-', '*', ' ')
            .replace(Regex("""\s+"""), " ")
        if (s.isEmpty()) return null

        val resolvedBrand = resolveKnownDescriptor(s)
        if (resolvedBrand != null) return resolvedBrand

        s = s.replace(acquirerPrefixRegex, "").trim()
        val resolvedAfterStrip = resolveKnownDescriptor(s)
        if (resolvedAfterStrip != null) return resolvedAfterStrip

        s = s.replace('*', ' ')
            .replace('_', ' ')
            .replace(Regex("""([a-zà-ÿ])([A-ZÀ-Ý])"""), "$1 $2")
            .replace(corporateSuffixRegex, "")
            .replace(Regex("""\s+"""), " ")
            .trim('-', '.', ',', ' ')

        if (s.isEmpty()) return null

        val f = fold(s)
        if (f in rejectedMerchantFolded) return null
        if (f == fold(bankName)) return null
        if (f.startsWith("cartao ") || f.startsWith("final ") || f.startsWith("ourocard ")) return null

        val hasLetter = s.any { it.isLetter() }
        if (!hasLetter && s != "99") return null
        if (s.length < 2) return null

        return prettifyCasing(s).take(38)
    }

    private fun resolveKnownDescriptor(raw: String): String? {
        val f = fold(raw).replace(Regex("""\s+"""), " ").trim()

        val ifoodSub = Regex("""^(?:dl\s*\*\s*)?(?:ifd|ifood)\s*\*\s*(.+)$""").find(f)
        if (ifoodSub != null) {
            val restRaw = raw.substringAfter('*').trim().trim('-', '.', ' ')
            val restFold = fold(restRaw)
            return if (restFold.isEmpty() || restFold == "ifood" || restFold == "ifd" || restFold.startsWith("club")) {
                "iFood"
            } else {
                "iFood · ${prettifyCasing(restRaw)}".take(38)
            }
        }

        return when {
            f == "99" || f.startsWith("99 ") || f.startsWith("99*") || f == "99app" || f == "99pop" ||
                f.contains("99 tecnologia") || (f.startsWith("dl") && f.contains("99")) -> "99"
            f.contains("ubereats") || f.contains("uber eats") || f.contains("uber *eats") -> "Uber Eats"
            f.contains("uber one") || f.contains("uber *one") -> "Uber One"
            f.contains("uberrides") || f.contains("uber rides") || f.contains("uber *trip") ||
                f.contains("uber trip") || f.contains("uber *uber") || f == "uber" ||
                f == "uber do brasil" ||
                Regex("""^(?:dl|ebn|mp|pag)\s*\*\s*uber\b""").containsMatchIn(f) -> "Uber"
            f == "ifood" || f == "ifd" -> "iFood"
            f.contains("rappi") -> "Rappi"
            f.contains("ze delivery") || f.contains("zedelivery") -> "Zé Delivery"
            f.contains("netflix") -> "Netflix"
            f.contains("spotify") -> "Spotify"
            f.contains("youtube premium") -> "YouTube Premium"
            f.contains("youtube music") -> "YouTube Music"
            f.contains("youtube") || f.contains("google *youtube") -> "YouTube"
            f.contains("google one") -> "Google One"
            f.contains("apple.com/bill") || f.contains("apple combill") || f.contains("itunes.com/bill") -> "Apple"
            f.contains("amazon prime") || f.contains("prime video") || f.contains("amzn prime") -> "Amazon Prime"
            f.contains("amazon") || f.startsWith("amzn") || f.startsWith("amz*") -> "Amazon"
            f.contains("meli+") -> "Meli+"
            f.contains("mercadolivre") || f.contains("mercado livre") -> "Mercado Livre"
            f.contains("shpp") || f.contains("shopee") -> "Shopee"
            f.contains("aliexpress") -> "AliExpress"
            f.contains("shein") -> "Shein"
            f.contains("steamgames") || f.contains("steampowered") || f == "steam" || f.endsWith("*steam") -> "Steam"
            f.contains("playstation") || f.contains("sony playst") -> "PlayStation"
            f.contains("xbox") || f.contains("microsoft*xbox") -> "Xbox"
            f.contains("nintendo") -> "Nintendo"
            f.contains("chatgpt") || f.contains("openai") -> "ChatGPT"
            f.contains("claude.ai") || f.contains("anthropic") -> "Claude"
            f.contains("disney+") || f.contains("disney plus") -> "Disney+"
            f.contains("hbo max") || f == "max.com" -> "Max"
            f.contains("globoplay") -> "Globoplay"
            f.contains("crunchyroll") -> "Crunchyroll"
            f.contains("canva") -> "Canva"
            f.contains("mcdonalds") || f.contains("mc donalds") || f.contains("arcos dourados") -> "McDonald's"
            f.contains("burger king") || f.contains("bk brasil") -> "Burger King"
            f.contains("starbucks") -> "Starbucks"
            f.contains("drogasil") -> "Drogasil"
            f.contains("droga raia") || f.contains("drogaraia") -> "Droga Raia"
            f.contains("pague menos") -> "Pague Menos"
            f.contains("smartfit") || f.contains("smart fit") -> "Smart Fit"
            f.contains("sem parar") || f.contains("semparar") -> "Sem Parar"
            f.contains("veloe") -> "Veloe"
            else -> null
        }
    }

    private fun prettifyCasing(input: String): String {
        val letters = input.filter { it.isLetter() }
        if (letters.isEmpty()) return input
        val mostlyUpper = letters.count { it.isUpperCase() } >= (letters.length * 0.8).toInt()
        if (!mostlyUpper) return input

        return input.lowercase(Locale("pt", "BR"))
            .split(' ')
            .mapIndexed { idx, word ->
                if (word.isEmpty()) {
                    word
                } else if (idx > 0 && word in lowercaseParticles) {
                    word
                } else {
                    word.replaceFirstChar { ch ->
                        if (ch.isLowerCase()) ch.titlecase(Locale("pt", "BR")) else ch.toString()
                    }
                }
            }
            .joinToString(" ")
    }

    private fun fold(input: String): String {
        val norm = Normalizer.normalize(input, Normalizer.Form.NFD)
        return norm.replace(Regex("""\p{Mn}+"""), "").lowercase(Locale.ROOT)
    }
}
