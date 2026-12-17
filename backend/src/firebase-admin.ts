import { applicationDefault, cert, getApps, initializeApp, type App, type ServiceAccount } from 'firebase-admin/app';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { getMessaging, type Messaging } from 'firebase-admin/messaging';

const appName = 'fieldops-admin';
let messaging: Messaging | null | undefined;
let firestore: Firestore | null | undefined;
let configurationWarningLogged = false;
let firestoreWarningLogged = false;

type FirebaseEnvironment = NodeJS.ProcessEnv;

function warnConfiguration(error?: unknown) {
  if (configurationWarningLogged) return;
  configurationWarningLogged = true;
  const detail = error instanceof Error ? `: ${error.message}` : '';
  console.warn(`[push] Firebase messaging is disabled${detail}`);
}

function serviceAccountFromEnvironment(env: FirebaseEnvironment): ServiceAccount | null {
  if (env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    const parsed = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON) as ServiceAccount;
    if (!parsed.projectId || !parsed.clientEmail || !parsed.privateKey) {
      throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON is missing required fields');
    }
    return parsed;
  }

  const projectId = env.FIREBASE_PROJECT_ID;
  const clientEmail = env.FIREBASE_CLIENT_EMAIL;
  const privateKey = env.FIREBASE_PRIVATE_KEY?.replace(/\\n/g, '\n');
  if (!projectId && !clientEmail && !privateKey) return null;
  if (!projectId || !clientEmail || !privateKey) {
    throw new Error('FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL and FIREBASE_PRIVATE_KEY must be set together');
  }
  return { projectId, clientEmail, privateKey };
}

function configuredApp(env: FirebaseEnvironment): App | null {
  const existing = getApps().find((candidate) => candidate.name === appName);
  if (existing) return existing;

  const serviceAccount = serviceAccountFromEnvironment(env);
  if (serviceAccount) {
    return initializeApp(
      {
        credential: cert(serviceAccount),
        projectId: serviceAccount.projectId,
      },
      appName,
    );
  }

  if (env.FIREBASE_USE_APPLICATION_DEFAULT_CREDENTIALS === 'true') {
    return initializeApp(
      {
        credential: applicationDefault(),
        projectId: env.FIREBASE_PROJECT_ID,
      },
      appName,
    );
  }

  return null;
}

/**
 * Returns a configured Firebase Messaging client, or null when push delivery is
 * intentionally unavailable. Configuration errors are logged once and are
 * never allowed to interrupt an API request or a database transaction.
 */
export function firebaseMessaging(env: FirebaseEnvironment = process.env): Messaging | null {
  if (messaging !== undefined) return messaging;
  if (env.FIREBASE_PUSH_ENABLED === 'false') return (messaging = null);
  try {
    const app = configuredApp(env);
    messaging = app ? getMessaging(app) : null;
    if (!messaging) warnConfiguration();
  } catch (error) {
    messaging = null;
    warnConfiguration(error);
  }
  return messaging;
}

/**
 * Returns the server-only Firestore client used for the Admin operational
 * mirror. Flutter clients never receive these credentials and Firestore rules
 * deny direct client access.
 */
export function firebaseFirestore(env: FirebaseEnvironment = process.env): Firestore | null {
  if (firestore !== undefined) return firestore;
  if (env.FIREBASE_SYNC_ENABLED !== 'true') return (firestore = null);
  try {
    const app = configuredApp(env);
    firestore = app ? getFirestore(app) : null;
    if (!firestore && !firestoreWarningLogged) {
      firestoreWarningLogged = true;
      console.warn('[firebase-sync] Firestore mirror is disabled: credentials are not configured');
    }
  } catch (error) {
    firestore = null;
    if (!firestoreWarningLogged) {
      firestoreWarningLogged = true;
      const detail = error instanceof Error ? `: ${error.message}` : '';
      console.warn(`[firebase-sync] Firestore mirror is disabled${detail}`);
    }
  }
  return firestore;
}

