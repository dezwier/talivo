# A1.1 model comparison · 21 December 2026

Keep GPT-6.1 Terra for both jobs. Luna saved about 88% of generation cost but
received more serious flags across both tasks. These figures are from the
completed run with Talivo prompts at `26b5c5c9`. An interrupted earlier run is
excluded.

|Task|Model|Clean|Minor flags|Serious flags|Preferred|Generation USD|
|---|---|---:|---:|---:|---:|---:|
|Lemmas|Terra|818|170|12|280|0.523615|
|Lemmas|Luna|671|213|116|102|0.065121|
|English breakdowns|Terra|928|46|26|283|0.470515|
|English breakdowns|Luna|796|146|58|82|0.056995|
|Other breakdowns|Terra|346|41|13|114|0.202665|
|Other breakdowns|Luna|303|64|33|55|0.024839|

Each model translated the same 100 public A1.1 words into Lithuanian, German,
Spanish, Russian, Arabic, Hindi, Japanese, Mandarin, Turkish and Xhosa.
Both models explained the same validated Terra headwords in English. Additional
runs explained Lithuanian in German, German in Spanish, Spanish in French and
Russian in Lithuanian. Each job used 25 items per call and low reasoning.
Costs use observed token counts and [standard API rates](https://developers.openai.com/api/docs/pricing).
All 1,400 breakdowns per model parsed. One Luna lemma failed gender validation.
Scores cover the original batch outputs, without per-item repairs.

GPT-6.2 Sol reviewed pairs in independently randomized order without model
names. It scored both outputs and separately selected the better one or a tie.
A serious flag indicates a potentially misleading error such as a wrong form
or an incorrect grammar rule. Review cost $1.546406. Individual flags,
especially for pronunciation, warrant speaker review. The grades measure the
whole card, including examples, forms and IPA. They are not headword error rates.

For Lithuanian, Luna had 34 serious lemma flags against Terra's one, many
concerning pronunciation. The English breakdowns were closer. Both models
received 90 clean grades, with six serious flags for Terra and two for Luna.
For German explanations of Lithuanian, Terra had three serious flags and
Luna had six. One Luna note taught “gera vaikas” in place of “geras vaikas”.

This test covers one beginner word pack. It cannot establish quality on
sentences, advanced topics or all language pairs.
