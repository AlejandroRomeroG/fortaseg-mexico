function (model, monitor = NA, data = NA, n.chains = NA, inits = NA, 
    burnin = 4000, sample = 10000, adapt = 1000, noread.monitor = NULL, 
    datalist = NA, initlist = NA, jags = runjags.getOption("jagspath"), 
    silent.jags = runjags.getOption("silent.jags"), modules = runjags.getOption("modules"), 
    factories = runjags.getOption("factories"), summarise = TRUE, 
    mutate = NA, thin = 1, keep.jags.files = FALSE, tempdir = runjags.getOption("tempdir"), 
    jags.refresh = 0.1, batch.jags = silent.jags, method = runjags.getOption("method"), 
    method.options = list(), ...) 
{
    listwarn <- FALSE
    if (!identical(datalist, NA)) {
        listwarn <- TRUE
        if (!identical(data, NA)) 
            stop("Arguments cannot be supplied for both datalist and data - please use the data argument only")
        data <- datalist
    }
    if (!identical(initlist, NA)) {
        listwarn <- TRUE
        if (!identical(inits, NA)) 
            stop("Arguments cannot be supplied for both initlist and inits - please use the inits argument only")
        inits <- initlist
    }
    if (listwarn) 
        warning("The datalist and initlist arguments are deprecated and will be removed from a future version of runjags - please use the data and inits arguments instead")
    if (identical(data, NA)) 
        data <- parent.frame()
    if (is.null(inits) || identical(inits, NA)) 
        inits <- parent.frame()
    if (!identical(method.options, list())) 
        swcat("Note:  the method.options argument is deprecated and will be removed from a future release of runjags\n")
    method <- getrunjagsmethod(method)
    obj <- setup.jagsfile(model = model, n.chains = n.chains, 
        data = data, inits = inits, monitor = monitor, modules = modules, 
        factories = factories, jags = jags, call.setup = TRUE, 
        method = method, mutate = mutate)
    res <- extend.jags(runjags.object = obj, add.monitor = character(0), 
        drop.monitor = character(0), drop.chain = numeric(0), 
        combine = FALSE, burnin = burnin, sample = sample, adapt = adapt, 
        noread.monitor = noread.monitor, jags = jags, silent.jags = silent.jags, 
        summarise = summarise, thin = thin, keep.jags.files = keep.jags.files, 
        tempdir = tempdir, jags.refresh = jags.refresh, batch.jags = batch.jags, 
        method = method, method.options = method.options, ...)
    return(res)
}
