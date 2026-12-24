function limits = pca_control_limits(lambda, k, n, confidence)
%PCA_CONTROL_LIMITS Upper limits for a new PCA observation.
% lambda contains all training eigenvalues in descending order.
% k is the number of retained components, n the complete training count.
% confidence is the lower-tail probability, e.g. 0.99.

lambda = double(lambda(:));
validateattributes(lambda, {'double'}, {'real','finite','nonnegative','vector','nonempty'});
validateattributes(k, {'numeric'}, {'scalar','integer','positive','finite'});
validateattributes(n, {'numeric'}, {'scalar','integer','finite','>',k});
validateattributes(confidence, {'numeric'}, {'scalar','finite','>',0.5,'<',1});
if k >= numel(lambda) || any(lambda(1:k) <= 0)
    error('pcaLimits:NoResidualSpace', ...
        'Q requires positive residual variance. Retain fewer components.');
end
if any(diff(lambda) > 0)
    error('pcaLimits:UnsortedEigenvalues', 'Eigenvalues must be in descending order.');
end

% Requested Fisher limit C_T = ((n+1)*k/(n-k)) F_conf(k,n-k).
fCritical = finv(confidence, k, n-k);
limits.T2 = ((n+1)*k/(n-k)) * fCritical;

% Jackson–Mudholkar approximation using discarded eigenvalues.
residualLambda = lambda(k+1:end);
theta1 = sum(residualLambda);
theta2 = sum(residualLambda.^2);
theta3 = sum(residualLambda.^3);
if theta1 <= 0 || theta2 <= 0
    error('pcaLimits:NoResidualVariance', 'Q requires positive residual variance.');
end
h0 = 1 - 2*theta1*theta3/(3*theta2^2);
z = norminv(confidence);
if abs(h0) < 1e-8
    % Continuous h0 -> 0 limit of the power transformation.
    qLimit = theta1 * exp(z*sqrt(2*theta2)/theta1 - theta2/theta1^2);
else
    % Signed h0 keeps the upper quantile on the correct side when h0 < 0.
    delta = z*sqrt(2*theta2)*h0/theta1 + ...
        theta2*h0*(h0-1)/theta1^2;
    if delta <= -1 || ~isfinite(delta)
        error('pcaLimits:InvalidJM', ...
            'Jackson–Mudholkar approximation is undefined for this spectrum and confidence.');
    end
    qLimit = theta1 * exp(log1p(delta)/h0);
end
if ~isfinite(qLimit) || qLimit <= 0 || ~isfinite(limits.T2)
    error('pcaLimits:InvalidLimit', 'Control limits must be finite and positive.');
end
limits.Q = qLimit;
limits.method = 'Fisher + Jackson-Mudholkar';
limits.confidence = confidence;
limits.nTrain = n;
limits.k = k;
limits.fCritical = fCritical;
limits.theta = [theta1 theta2 theta3];
limits.h0 = h0;
limits.z = z;
end
