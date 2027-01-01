<<<<<<< HEAD
const VALID_CATEGORIES = ['Fire', 'Security', 'Medical', 'General', 'Unknown'];
const VALID_SEVERITIES = ['Critical', 'High', 'Medium', 'Low', 'Unknown'];

function normalizeCategory(raw) {
  if (!raw || typeof raw !== 'string') return 'Unknown';
  const cleaned = raw.trim().toLowerCase();
  if (
    cleaned.includes('unknown') ||
    cleaned.includes('unintelligible') ||
    cleaned.includes('غير واضح') ||
    cleaned.includes('مجهول')
  ) {
    return 'Unknown';
  }
  if (
    cleaned.includes('fire') ||
    cleaned.includes('حريق') ||
    cleaned.includes('نار') ||
    cleaned.includes('دخان') ||
    cleaned.includes('كهرب')
  ) {
    return 'Fire';
  }
  if (
    cleaned.includes('sec') ||
    cleaned.includes('امن') ||
    cleaned.includes('أمن') ||
    cleaned.includes('سرقة') ||
    cleaned.includes('تهديد') ||
    cleaned.includes('شجار')
  ) {
    return 'Security';
  }
  if (
    cleaned.includes('med') ||
    cleaned.includes('طب') ||
    cleaned.includes('إسعاف') ||
    cleaned.includes('اسعاف') ||
    cleaned.includes('اصابة') ||
    cleaned.includes('إصابة') ||
    cleaned.includes('إغماء') ||
    cleaned.includes('اغماء') ||
    cleaned.includes('نزيف')
  ) {
    return 'Medical';
  }
  if (cleaned.includes('general') || cleaned.includes('عام')) {
    return 'General';
  }
  const exact = VALID_CATEGORIES.find((c) => c.toLowerCase() === cleaned);
  return exact || 'Unknown';
}

function normalizeSeverity(raw) {
  if (!raw || typeof raw !== 'string') return 'Unknown';
  const cleaned = raw.trim().toLowerCase();
  if (
    cleaned.includes('unknown') ||
    cleaned.includes('غير واضح') ||
    cleaned.includes('مجهول') ||
    cleaned.includes('مراجعة')
  ) {
    return 'Unknown';
  }
  if (cleaned.includes('crit') || cleaned.includes('حرج')) return 'Critical';
  if (cleaned.includes('low') || cleaned.includes('منخفض') || cleaned.includes('بسيط')) {
    return 'Low';
  }
  if (cleaned.includes('med') || cleaned.includes('متوسط')) return 'Medium';
  if (cleaned.includes('high') || cleaned.includes('عال') || cleaned.includes('عالي')) {
    return 'High';
  }
  const exact = VALID_SEVERITIES.find((s) => s.toLowerCase() === cleaned);
  return exact || 'Unknown';
}
=======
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
>>>>>>> main

 function clampConfidence(value) {
   const num = Number(value);
   if (!Number.isFinite(num)) return 0;
   return Math.max(0, Math.min(1, num));
 }

<<<<<<< HEAD
function isUnintelligiblePlaceholder(text) {
  if (!text || typeof text !== 'string') return true;
  const cleaned = text.trim().toLowerCase();
  return (
    cleaned.includes('unintelligible audio transmission') ||
    cleaned.includes('audio is unintelligible') ||
    cleaned.includes('cannot hear') ||
    cleaned.includes('no speech detected')
  );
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
=======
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
>>>>>>> main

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

<<<<<<< HEAD
async function analyzeSosAudio({
  buffer,
  mimeType = 'audio/m4a',
  fallbackCategory = 'Unknown',
}) {
  const apiKey = process.env.GEMINI_API_KEY;
  const model =
    process.env.GEMINI_SOS_MODEL ||
    process.env.GEMINI_MODEL ||
    'gemini-2.5-flash';
  const safeFallback = normalizeCategory(fallbackCategory);
  const resolvedMimeType = resolveAudioMimeType(mimeType);

  if (!apiKey) {
    return {
      category: safeFallback,
      severity: 'Unknown',
      location: '',
      transcript: '',
      confidence: 0,
      summary: '',
      triageSource: 'FALLBACK',
      model,
      modelVersion: model,
    };
  }

  if (!buffer || !Buffer.isBuffer(buffer) || buffer.length === 0) {
    return {
      category: safeFallback,
      severity: 'Unknown',
      location: '',
      transcript: '',
      confidence: 0,
      summary: '',
      triageSource: 'FALLBACK',
      model,
      modelVersion: model,
    };
  }
=======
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
>>>>>>> main

   const endpoint = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
     model
   )}:generateContent?key=${encodeURIComponent(apiKey)}`;

<<<<<<< HEAD
  const prompt = [
    'You are an emergency triage assistant for a university campus SOS system.',
    'Listen carefully to the audio recording and preserve the exact spoken language (Arabic—including Jordanian/Levantine dialect—or English). Do NOT translate Arabic speech into English.',
    'Return ONLY a valid JSON object (no markdown, no extra text) with:',
    '- "transcript": exact transcription in the spoken language (use "" if unclear or silent; never output placeholder phrases like "Unintelligible audio transmission received").',
    '- "category": one of "Fire", "Security", "Medical", "General", or "Unknown" (use "Unknown" if unclear; do NOT force "Low" or guess when speech is missing).',
    '- "severity": one of "Critical", "High", "Medium", "Low", or "Unknown" (use "Unknown" for manual review when speech is unclear or silent).',
    '- "location": extracted building, floor, lab, or room in the spoken language ("" if not mentioned).',
    '- "summary": concise one-line emergency summary in the spoken language ("" if unclear).',
    '- "confidence": number between 0 and 1 (0 if unclear).',
  ].join('\n');
=======
   const prompt = [
     'You are an emergency triage assistant for a university campus SOS system.',
     'Listen to the audio recording and return ONLY a valid JSON object (no markdown, no extra text) with:',
     '- "transcript": exact transcription of what was said (Arabic or English as spoken; empty string if unintelligible).',
     '- "category": one of "Fire", "Security", "Medical", "General".',
     '- "confidence": number between 0 and 1.',
     '- "summary": concise one-line emergency summary.',
   ].join('\n');
>>>>>>> main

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

<<<<<<< HEAD
    const rawTranscript =
      typeof parsed.transcript === 'string' ? parsed.transcript.trim() : '';
    const transcript = isUnintelligiblePlaceholder(rawTranscript)
      ? ''
      : rawTranscript;

    const location =
      typeof parsed.location === 'string' ? parsed.location.trim() : '';

    const rawSummary =
      typeof parsed.summary === 'string' ? parsed.summary.trim() : '';
    const summary = isUnintelligiblePlaceholder(rawSummary)
      ? transcript
      : (rawSummary || transcript);

    const hasSpeech = transcript.length > 0;
    const category = hasSpeech
      ? normalizeCategory(parsed.category || safeFallback)
      : 'Unknown';

    const normalizedSeverity = normalizeSeverity(parsed.severity);
    const severity = hasSpeech
      ? (normalizedSeverity === 'Unknown' ? 'High' : normalizedSeverity)
      : 'Unknown';

    const confidence = hasSpeech ? clampConfidence(parsed.confidence) : 0;

    return {
      category,
      severity,
      location,
      transcript,
      confidence,
      summary,
      triageSource: 'GEMINI',
      model,
      modelVersion: model,
    };
  } catch (err) {
    console.error('Gemini SOS audio analysis error:', err.message || err);
    return {
      category: safeFallback,
      severity: 'Unknown',
      location: '',
      transcript: '',
      confidence: 0,
      summary: '',
      triageSource: 'FALLBACK',
      model,
      modelVersion: model,
    };
  }
}
=======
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
>>>>>>> main

 module.exports = {
   analyzeSosAudio,
   normalizeCategory,
   VALID_CATEGORIES,
 };