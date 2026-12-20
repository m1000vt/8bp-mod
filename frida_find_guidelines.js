// Roda num iPhone jailbroken com frida-server:
// frida -U -n pool -l frida_find_guidelines.js
// Objetivo: achar classes/métodos de guideline na 56.36.1

const needles = ['guideline','trajectory','prediction','cueball','wideguide','aimline','noGuidelines','extended'];

if (ObjC.available) {
  for (const cls of Object.keys(ObjC.classes)) {
    const lc = cls.toLowerCase();
    if (!needles.some(n => lc.includes(n))) continue;
    console.log('[class] ' + cls);
    try {
      const methods = ObjC.classes[cls].$ownMethods;
      for (const m of methods) {
        const ml = m.toLowerCase();
        if (needles.some(n => ml.includes(n))) console.log('  [m] ' + m);
      }
    } catch(e) {}
  }
} else {
  console.log('ObjC runtime not available');
}
