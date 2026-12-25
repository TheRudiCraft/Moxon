# Überschrift 1
## Überschrift 2
### Überschrift 3 mit $x^2$
#### Überschrift 4

Hier ist **fett**, *kursiv*, ***fett und kursiv***, ~~durchgestrichen~~, `Code im Text` und ein [Link zu Wikipedia](https://de.wikipedia.org/wiki/Pythagoras). Eine Adresse geht auch so: https://www.tagesschau.de. **Preis:**30 €, das Fettgedruckte klebt am Text und klappt trotzdem.

Zeile eins
Zeile zwei nach einem einfachen Umbruch<br>Zeile drei, dazu H<sub>2</sub>O und m<sup>2</sup>.

> Ein Zitat mit **fetter Stelle**.
>
> > Ein Zitat im Zitat.
>
> - Liste im Zitat

---

## Listen

- Milch
- Brot
  - hell
  - dunkel
    - mit Körnern
- Eier

1. Erst den Ofen vorheizen
2. Dann den Teig rühren:

   ```bash
   echo "Code in einer Liste"
   ```

3. Zum Schluss backen, $t = 45\,\text{min}$
   1. unten
   2. oben

- [x] Einkaufen
- [ ] Kochen
- [ ] Abwaschen

## Tabelle

| Gerät | RAM | Preis | Bemerkung | Formel |
|:------|:---:|------:|-----------|--------|
| iPhone 16 Pro Max | 8 GB | 1.449 € | läuft **gut** | $a^2$ |
| iPhone 15 | 6 GB | 849 $ | mit `Code` und ~~altem Preis~~ | $\frac{1}{2}$ |
| Ein sehr langer Name, der die Spalte breit macht | 4 GB | 99,99 £ | eher nicht | $\vert x \vert$ |

## Code

```swift
struct Punkt: Codable {
  let x: Double  // Kommentar
  var name = "Köln"

  func abstand(zu anderer: Punkt) -> Double {
    (pow(x - anderer.x, 2) + 1).squareRoot()
  }
}
```

```python
def ist_primzahl(n: int) -> bool:
    """Prüft, ob n eine Primzahl ist."""
    if n < 2:
        return False
    return all(n % teiler != 0 for teiler in range(2, int(n**0.5) + 1))
```

## Formeln

Im Text: Die Fläche ist $A = \pi r^2$, die Lösung \(x_{1,2} = -\frac{p}{2} \pm \sqrt{\left(\frac{p}{2}\right)^2 - q}\) und das Integral $\int_0^1 x\,dx = \frac{1}{2}$. Ein Preis wie 30 $ oder $5 bis $10 bleibt ein Preis, und 2*3*4 bleibt eine Rechnung.

Abgesetzt mit Dollarzeichen:

$$\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}$$

Abgesetzt mit Klammern:

\[
\sum_{k=1}^{n} k = \frac{n(n+1)}{2} \qquad \lim_{x \to 0} \frac{\sin x}{x} = 1
\]

Ein Rechenweg:

$$
\begin{aligned}
3(x + 2) - 4 &= 2x + 7 && | \text{ ausmultiplizieren} \\
3x + 2 &= 2x + 7 && | -2x - 2 \\
x &= 5
\end{aligned}
$$

Fallunterscheidung, Matrizen und Vektoren:

$$f(x) = \begin{cases} x^2 & \text{für } x \geq 0 \\ -x & \text{sonst} \end{cases}$$

$$\begin{pmatrix} 1 & 2 \\ 3 & 4 \end{pmatrix} \cdot \vec{v} = \begin{pmatrix} 5 \\ 11 \end{pmatrix}, \quad \det A = \begin{vmatrix} 1 & 2 \\ 3 & 4 \end{vmatrix} = -2$$

Mengen und griechische Buchstaben: $\mathbb{N} \subset \mathbb{Z} \subset \mathbb{Q} \subset \mathbb{R}$, $\{ x \in \mathbb{R} \mid x > 0 \}$, $\alpha, \beta, \gamma, \Delta, \Omega$.

Einheiten und Chemie: $v = 50\,\frac{\text{km}}{\text{h}} \approx 13{,}9\,\mathrm{m/s}$, $\pu{9.81 m s-2}$, $\SI{20}{\celsius}$, $\ce{H2O}$, $\ce{SO4^2-}$.

$$\ce{CO2 + C <=>[\Delta] 2CO} \qquad \ce{H2SO4 + 2NaOH -> Na2SO4 + 2H2O}$$

Eine sehr lange Formel zum Wischen:

$$(a+b)^6 = a^6 + 6a^5b + 15a^4b^2 + 20a^3b^3 + 15a^2b^4 + 6ab^5 + b^6 \quad\text{und}\quad e^x = 1 + x + \frac{x^2}{2!} + \frac{x^3}{3!} + \frac{x^4}{4!} + \dots$$

Etwas, das es nicht gibt, wird lesbarer Text: $\gibtesnicht{x} + \frac{1}{2}$

## Zeichen

Deutsch: äöüß ÄÖÜẞ „Anführung“ ‚einfach‘ … Schüler*innen
Französisch: ça, œuvre, île. Polnisch: Zażółć gęślą jaźń. Türkisch: ığüşöç İ. Vietnamesisch: Tiếng Việt.
Griechisch: Καλημέρα. Russisch: Привет, как дела? Ukrainisch: Їжак.
日本語: こんにちは世界。 中文：你好，世界。 한국어: 안녕하세요. हिन्दी: नमस्ते दुनिया। ไทย: สวัสดี

مرحبا بالعالم، هذا نص باللغة العربية مع رقم 123 وكلمة **مهمة**.

שלום עולם, זה טקסט בעברית עם English באמצע.

Währungen: € $ £ ¥ ₺ ₽ ₹ ₿ ₩ ₴ ¢. Pfeile: ← → ↑ ↓ ⇒ ⇔ ↔ ➜. Hoch und tief: x² x³ xⁿ H₂O CO₂ ½ ¾ ‰ °C.
Emojis: 😀 👍🏽 👨‍👩‍👧‍👦 🏳️‍🌈 🇩🇪 ❤️ 1️⃣ 🧑🏾‍💻
