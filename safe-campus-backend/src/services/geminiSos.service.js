 const VALID_CATEGORIES = ['Fire', 'Security', 'Medical', 'General'];

 function normalizeCategory(raw) {
   if (!raw || typeof raw !== 'string') return 'General';
   const cleaned = raw.trim().toLowerCase();
   if (cleaned.includes('fire') || cleaned.includes('حريق') || cleaned.includes('نار')) {
     return 'Fire';
   }
   if (
     cleaned.includes('sec') ||
     cleaned.includes('امن') ||
     cleaned.includes('أمن') ||
     cleaned.includes('سرقة') ||
     cleaned.includes('تهديد')
   ) {
     return 'Security';
   }
   if (
     cleaned.includes('med') ||
     cleaned.includes('طب') ||
     cleaned.includes('إسعاف') ||
     cleaned.includes('اصابة') ||
     cleaned.includes('إصابة') ||
     cleaned.includes('إغماء')
   ) {
     return 'Medical';
   }
   const exact = VALID_CATEGORIES.find((c) => c.toLowerCase() === cleaned);
   return exact || 'General';
 }

 function clampConfidence(value) {
   const num = Number(value);
   if (!Number.isFinite(num)) return 0;
   return Math.max(0, Math.min(1, num));
 }

 function extractJsonObject(text) {
   if (!text || typeof text !== 'string') return null;
   const fenced = text.match(/```(?:json)?\s*([\s\S]*?)```/i);
   const candidate = fenced ? fenced[1].trim() : text.trim();
   try {
     return JSON.parse(candidate);
   } catch (_) {
     const start = candidate.indexOf('{');
     const end = candidate.lastIndexOf('}');
     if (start !== -1 && end !== -1 && end > start) {
       try {
         return JSON.parse(candidate.slice(start, end + 1));
       } catch (_) {
         return null;
       }
     }
     return null;
   }
 }

 function resolveAudioMimeType(mimeType) {
   if (!mimeType || typeof mimeType !== 'string') return 'audio/mp4';
   const cleaned = mimeType.trim().toLowerCase();
   if (
     cleaned === 'application/octet-stream' ||
     cleaned === 'audio/m4a' ||
     cleaned === 'audio/x-m4a'
   ) {
     return 'audio/mp4';
   }
   return cleaned;
 }

 async function analyzeSosAudio({ buffer, mimeType = 'audio/m4a', fallbackCategory = 'General' }) {
   const apiKey = process.env.GEMINI_API_KEY;
   const model =
     process.env.GEMINI_SOS_MODEL ||
     process.env.GEMINI_MODEL ||
     'gemini-3.5-flash-lite';
   const safeFallback = normalizeCategory(fallbackCategory);
   const resolvedMimeType = resolveAudioMimeType(mimeType);

   if (!apiKey) {
     return {
       category: safeFallback,
       transcript: '',
       confidence: 0,
       summary: 'GEMINI_API_KEY is not configured',
       triageSource: 'FALLBACK',
       model,
     };
   }

   if (!buffer || !Buffer.isBuffer(buffer) || buffer.length === 0) {
     return {
       category: safeFallback,
       transcript: '',
       confidence: 0,
       summary: 'Empty audio buffer',
       triageSource: 'FALLBACK',
       model,
     };
   }

   const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
     model
   )}:generateContent?key=${encodeURIComponent(apiKey)}`;

   const prompt = [
     'You are an emergency triage assistant for a university campus SOS system.',
     'Listen to the audio recording and return ONLY a valid JSON object (no markdown, no extra text) with:',
     '- "transcript": exact transcription of what was said (Arabic or English as spoken; empty string if unintelligible).',
     '- "category": one of "Fire", "Security", "Medical", "General".',
     '- "confidence": number between 0 and 1.',
     '- "summary": concise one-line emergency summary.',
   ].join('\n');

   const body = {
     contents: [
       {
         parts: [
           { text: prompt },
           {
             inline_data: {
               mime_type: resolvedMimeType,
               data: buffer.toString('base64'),
             },
           },
         ],
       },
     ],
     generationConfig: {
       temperature: 0.1,
       responseMimeType: 'application/json',
     },
   };

   try {
     const response = await fetch(endpoint, {
       method: 'POST',
       headers: { 'Content-Type': 'application/json' },
       body: JSON.stringify(body),
     });

     if (!response.ok) {
       const errorText = await response.text().catch(() => '');
       throw new Error(`Gemini HTTP ${response.status}: ${errorText.slice(0, 300)}`);
     }

     const data = await response.json();
     const rawText =
       data?.candidates?.[0]?.content?.parts
         ?.map((p) => p?.text || '')
         .join('')
         .trim() || '';

     const parsed = extractJsonObject(rawText);
     if (!parsed) {
       throw new Error('Failed to parse Gemini JSON response');
     }

     return {
       category: normalizeCategory(parsed.category || safeFallback),
       transcript: typeof parsed.transcript === 'string' ? parsed.transcript.trim() : '',
       confidence: clampConfidence(parsed.confidence),
       summary: typeof parsed.summary === 'string' ? parsed.summary.trim() : '',
       triageSource: 'GEMINI',
       model,
     };
   } catch (err) {
     console.error('Gemini SOS audio analysis error:', err.message || err);
     return {
       category: safeFallback,
       transcript: '',
       confidence: 0,
       summary: 'Fallback triage due to AI service error',
       triageSource: 'FALLBACK',
       model,
     };
   }
 }

 module.exports = {
   analyzeSosAudio,
   normalizeCategory,
   VALID_CATEGORIES,
 };