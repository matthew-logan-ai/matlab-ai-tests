function [y, ziOut] = sosCascadeScalar(sos, x, ziIn)
%SOSCASCADESCALAR One sample through SOS (Direct Form II), matches C++ BiquadStep / sosfilt.

    nb = size(sos, 1);
    y = single(x);
    ziOut = ziIn;
    for i = 1:nb
        b0 = sos(i, 1);
        b1 = sos(i, 2);
        b2 = sos(i, 3);
        a1 = sos(i, 5);
        a2 = sos(i, 6);
        z1 = ziOut(2 * i - 1);
        z2 = ziOut(2 * i);
        outv = b0 * y + z1;
        z1n = b1 * y - a1 * outv + z2;
        z2n = b2 * y - a2 * outv;
        y = outv;
        ziOut(2 * i - 1) = z1n;
        ziOut(2 * i) = z2n;
    end
end
