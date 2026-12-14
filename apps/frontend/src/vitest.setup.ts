import { configure } from '@testing-library/react';

// Con toda la batería en paralelo, jsdom va lento y los findBy/waitFor de 1 s fallaban a veces (13/12/2026)
configure({ asyncUtilTimeout: 3000 });
